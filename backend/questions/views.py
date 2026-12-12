from django.db import transaction
from django.db.models import Count, Exists, OuterRef, Q
from rest_framework.generics import get_object_or_404
from django.http import FileResponse
from pathlib import Path
from django.core.exceptions import ValidationError as DjangoValidationError
from drf_spectacular.utils import extend_schema, extend_schema_view, OpenApiParameter, OpenApiTypes
from rest_framework import viewsets, mixins
from rest_framework.decorators import action
from rest_framework.response import Response
from rest_framework.exceptions import PermissionDenied, NotFound
from rest_framework.throttling import ScopedRateThrottle
from accounts.permissions import IsPatient, IsModerator, IsSpecialist
from medical.serializers import MeasurementSerializer, DocumentSerializer
from .models import Question, WorkflowEvent, NotificationReceipt, ModerationReceipt
from .serializers import MessageTranslationInput, MessageTranslationOutput, SendAnswerInput, PrivateMessageInput, PrivateMessageSerializer, PrivateMessagePage
from .serializers import (QuestionSerializer, CreateQuestionSerializer, ModerateSerializer, ClaimSerializer, ClarifySerializer,
                          DraftSerializer, ValidateAnswerSerializer, EmptySerializer, ContextSerializer, AnswerSerializer, FAQSourceSerializer, AITranslationSerializer, SuspensionSerializer, ReadNotificationsSerializer)
from .message_language import detect_language, translate_message
from . import services
from .dossier_submission import DossierSubmissionSerializer, document_content
from . import ai_assistance


@extend_schema_view(
    list=extend_schema(parameters=[
        OpenApiParameter(
            'queue',
            OpenApiTypes.STR,
            OpenApiParameter.QUERY,
            enum=['unread'],
            description='Ne retourner que les demandes non consultées dans la file du modérateur.',
        ),
    ]),
    moderate=extend_schema(responses=QuestionSerializer),
    claim=extend_schema(responses=QuestionSerializer),
    clarify=extend_schema(responses=QuestionSerializer),
    revoke=extend_schema(responses=QuestionSerializer),
    close=extend_schema(responses=QuestionSerializer),
    draft=extend_schema(responses=QuestionSerializer),
    validate_answer=extend_schema(responses=QuestionSerializer),
)
class QuestionViewSet(mixins.CreateModelMixin, mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    throttle_scope = None
    serializer_class = QuestionSerializer
    queryset = Question.objects.all()
    search_fields = ['text']

    @extend_schema(methods=['GET'], responses=PrivateMessagePage,
                   parameters=[OpenApiParameter('page', OpenApiTypes.INT, OpenApiParameter.QUERY)])
    @extend_schema(methods=['POST'], request=PrivateMessageInput, responses={201: PrivateMessageSerializer})
    @action(detail=True, methods=['get', 'post'], url_path='private-messages')
    def private_messages(self, request, pk=None):
        user = request.user
        if request.method == 'GET':
            with transaction.atomic():
                question = self.conversation(request, pk, lock=True)
                page = self.paginate_queryset(question.private_messages.filter(specialist_id=question.specialist_id))
                response = self.get_paginated_response(PrivateMessageSerializer(page, many=True).data)
                response.data['answer'] = AnswerSerializer(self.approved_answer(question)).data
                response.data['read_only'] = question.status == 'closed'
                return response
        question = self.conversation(request, pk)
        if question.status == 'closed':
            raise PermissionDenied('La conversation est clôturée.')
        serializer = PrivateMessageInput(data=request.data)
        serializer.is_valid(raise_exception=True)
        translations = {}
        if user.role == 'patient':
            previous = question.private_messages.filter(specialist_id=question.specialist_id, sender_role='specialist').first()
            answer = self.approved_answer(question)
            target = detect_language(previous.text if previous else answer.text, question.specialist.language)
            translated = translate_message(serializer.validated_data['text'], target)
            if translated:
                translations[target] = translated
        with transaction.atomic():
            current = self.conversation(request, pk, lock=True)
            if current.status == 'closed' or current.specialist_id != question.specialist_id or current.revision != question.revision:
                raise PermissionDenied()
            message = current.private_messages.create(specialist_id=current.specialist_id, translations=translations,
                                                      sender_role=user.role, **serializer.validated_data)
        return Response(PrivateMessageSerializer(message).data, status=201)

    def retrieve(self, request, *args, **kwargs):
        question = self.get_object()
        if request.user.role == 'moderator':
            ModerationReceipt.objects.update_or_create(
                moderator=request.user,
                question=question,
                defaults={'question_updated_at': question.updated_at},
            )
        return Response(self.get_serializer(question).data)

    @staticmethod
    def approved_answer(question):
        return get_object_or_404(question.answers, revision=question.revision, specialist_id=question.specialist_id,
                                 validated_at__isnull=False)

    def conversation(self, request, pk, lock=False):
        user = request.user
        if user.role not in ('patient', 'specialist'):
            raise PermissionDenied()
        participants = {'patient': user} if user.role == 'patient' else {'specialist': user}
        queryset = Question.objects.select_for_update(of=('self',)) if lock else Question.objects.all()
        question = get_object_or_404(queryset, pk=pk,
                                     patient__deleted_at__isnull=True, **participants)
        if (not question.consent or question.revoked_at or not question.specialist_id
                or question.status not in ('answered', 'closed')
                or not question.answers.filter(revision=question.revision,
                                               specialist_id=question.specialist_id,
                                               validated_at__isnull=False).exists()
                or (user.role == 'specialist' and not user.professional_verified)):
            raise NotFound()
        return question

    @extend_schema(request=MessageTranslationInput, responses=MessageTranslationOutput)
    @action(detail=True, methods=['post'], url_path='message-translation')
    def message_translation(self, request, pk=None):
        question = self.conversation(request, pk)
        serializer = MessageTranslationInput(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        messages = question.private_messages.filter(specialist_id=question.specialist_id)
        answer = self.approved_answer(question)
        if values.get('message_id'):
            item = get_object_or_404(messages, pk=values['message_id'])
            if item.sender_role == request.user.role:
                raise NotFound()
        else:
            if request.user.role != 'patient' or values.get('revision') != question.revision:
                raise NotFound()
            item = answer
        target = values['language']
        if request.user.role == 'specialist':
            previous = messages.filter(sender_role='specialist', pk__lt=item.pk).first()
            target = detect_language(previous.text if previous else answer.text, request.user.language)
        else:
            previous = (messages.filter(sender_role='patient', pk__lt=item.pk).first()
                        if values.get('message_id') else None)
            target = detect_language(previous.text if previous else question.text, target)
        translation = item.translations.get(target, '')
        if not translation:
            translation = translate_message(item.text, target)
        with transaction.atomic():
            current = self.conversation(request, pk, lock=True)
            if current.revision != question.revision or current.specialist_id != question.specialist_id:
                raise NotFound()
            if translation and target not in item.translations:
                item.refresh_from_db(fields=['translations'])
                item.translations[target] = translation
                item.save(update_fields=['translations'])
        return Response({'text': translation, 'language': target})

    @extend_schema(request=SendAnswerInput, responses=QuestionSerializer)
    @action(detail=True, methods=['post'], permission_classes=[IsSpecialist], url_path='send-answer')
    @transaction.atomic
    def send_answer(self, request, pk=None):
        self.get_object()
        serializer = SendAnswerInput(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        text = values['text']
        question = services.draft(pk, request.user, text, detect_language(text, request.user.language),
                                  expected_revision=values['expected_revision'])
        question = services.validate_answer(pk, request.user, question.revision, text)
        return Response(QuestionSerializer(question, context=self.get_serializer_context()).data)

    def get_queryset(self):
        if getattr(self, 'swagger_fake_view', False):
            return self.queryset.none()
        user = self.request.user
        queryset = self.queryset.filter(patient__deleted_at__isnull=True).prefetch_related('events', 'answers')
        if user.role == 'patient':
            queryset = queryset.filter(patient=user)
        elif user.role == 'specialist':
            if not user.professional_verified:
                return queryset.none()
            assigned = Q(specialist=user, status__in=['assigned', 'review', 'answered', 'closed'])
            if user.is_active and user.email_verified and user.available:
                recipients = Question.recipients.through.objects.filter(question_id=OuterRef('pk'), user_id=user.pk)
                assigned |= Q(status='broadcast', specialty_sharing_consent=True) & Q(Exists(recipients))
            queryset = queryset.filter(assigned, consent=True)
        elif user.role == 'moderator':
            queryset = queryset.select_related('patient').annotate(patient_question_total=Count('patient__questions', distinct=True))
            if self.request.query_params.get('queue') == 'unread':
                receipt = ModerationReceipt.objects.filter(
                    moderator=user,
                    question_id=OuterRef('pk'),
                    question_updated_at=OuterRef('updated_at'),
                )
                queryset = queryset.annotate(moderation_consulted=Exists(receipt)).filter(
                    moderation_consulted=False,
                ).exclude(status__in=['answered', 'closed'])
        else:
            return queryset.none()
        queryset = queryset.order_by('-created_at', '-pk')
        state = self.request.query_params.get('status')
        return queryset.filter(status=state) if state else queryset

    def get_permissions(self):
        role_permissions = {'create': IsPatient, 'submit_dossier': IsPatient, 'notifications': IsPatient, 'read_notifications': IsPatient, 'translate': IsSpecialist, 'snapshot_document': IsSpecialist, 'suspend_patient': IsModerator, 'moderate': IsModerator, 'clarify': IsPatient,
                            'revoke': IsPatient, 'close': IsPatient, 'draft': IsSpecialist, 'claim': IsSpecialist,
                            'validate_answer': IsSpecialist, 'context': IsSpecialist, 'document': IsSpecialist,
                            'faq_source': IsModerator}
        if self.action in role_permissions:
            return [role_permissions[self.action]()]
        return super().get_permissions()

    def get_serializer_class(self):
        return {'create': CreateQuestionSerializer, 'moderate': ModerateSerializer, 'claim': ClaimSerializer, 'clarify': ClarifySerializer,
                'revoke': EmptySerializer, 'close': EmptySerializer, 'draft': DraftSerializer,
                'validate_answer': ValidateAnswerSerializer, 'context': ContextSerializer}.get(self.action, QuestionSerializer)

    def perform_create(self, serializer):
        serializer.save(patient=self.request.user)

    @extend_schema(request=DossierSubmissionSerializer, responses={201: QuestionSerializer})
    @action(detail=False, methods=['post'], url_path='submit-from-dossier')
    def submit_dossier(self, request):
        serializer = DossierSubmissionSerializer(data=request.data, context=self.get_serializer_context())
        serializer.is_valid(raise_exception=True)
        question = serializer.save()
        return Response(QuestionSerializer(question, context=self.get_serializer_context()).data, status=201)

    @extend_schema(responses=OpenApiTypes.OBJECT)
    @action(detail=False, methods=['get'])
    def notifications(self, request):
        events = WorkflowEvent.objects.filter(question__patient=request.user).exclude(actor=request.user).order_by('-created_at', '-pk')[:200]
        read = set(NotificationReceipt.objects.filter(patient=request.user, event__in=events).values_list('event_id', flat=True))
        return Response({'results': [{'id': event.pk, 'is_read': event.pk in read, 'question_id': str(event.question_id),
            'action': event.action, 'status': event.status, 'created_at': event.created_at,
            'detail': event.detail if event.action in ['clarify', 'reject'] else ''} for event in events], 'next': None})

    @extend_schema(request=ReadNotificationsSerializer, responses=OpenApiTypes.OBJECT)
    @action(detail=False, methods=['post'], url_path='read-notifications')
    @transaction.atomic
    def read_notifications(self, request):
        serializer = ReadNotificationsSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        ids = set(serializer.validated_data['ids'])
        events = WorkflowEvent.objects.filter(pk__in=ids, question__patient=request.user).exclude(actor=request.user)
        if events.count() != len(ids):
            raise NotFound('Notification inaccessible.')
        NotificationReceipt.objects.bulk_create([NotificationReceipt(patient=request.user, event=e) for e in events], ignore_conflicts=True)
        return Response({'read': len(ids)})

    def transition(self, request, service):
        question = self.get_object()
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        question = service(question.pk, request.user, **serializer.validated_data)
        return Response(QuestionSerializer(question, context=self.get_serializer_context()).data)

    @extend_schema(request=SuspensionSerializer, responses=QuestionSerializer)
    @action(detail=True, methods=['post'], url_path='suspend-patient')
    @transaction.atomic
    def suspend_patient(self, request, pk=None):
        from accounts.models import User
        question = self.get_object()
        serializer = SuspensionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        patient = User.objects.select_for_update().get(pk=question.patient_id)
        if patient.role != 'patient' or patient.is_staff or patient.is_superuser:
            raise PermissionDenied('Ce compte ne peut pas être suspendu ici.')
        if patient.is_active:
            patient.is_active = False
            patient.save(update_fields=['is_active'])
            WorkflowEvent.objects.create(question=question, actor=request.user, action='suspend_patient',
                status=question.status, detail=serializer.validated_data['detail'])
        question.patient = patient
        return Response(QuestionSerializer(question, context=self.get_serializer_context()).data)

    @action(detail=True, methods=['post'])
    def moderate(self, request, pk=None):
        return self.transition(request, services.moderate)

    @action(detail=True, methods=['post'])
    def claim(self, request, pk=None):
        return self.transition(request, services.claim)

    @action(detail=True, methods=['post'])
    def clarify(self, request, pk=None):
        return self.transition(request, services.clarify)

    @action(detail=True, methods=['post'])
    def revoke(self, request, pk=None):
        return self.transition(request, services.revoke)

    @action(detail=True, methods=['post'])
    def close(self, request, pk=None):
        return self.transition(request, services.close)

    @action(detail=True, methods=['post'])
    def draft(self, request, pk=None):
        return self.transition(request, services.draft)

    @action(detail=True, methods=['post'], url_path='validate')
    def validate_answer(self, request, pk=None):
        return self.transition(request, services.validate_answer)

    @action(detail=True, methods=['get'])
    @transaction.atomic
    def context(self, request, pk=None):
        question = get_object_or_404(self.get_queryset().select_for_update(of=('self',)), pk=pk)
        services.specialist_access(question, request.user)
        answer = question.answers.filter(revision=question.revision, specialist=request.user).first()
        return Response({'patient_context': question.shared_snapshot.get('patient_context', {}), 'measurements': MeasurementSerializer(question.measurements.all(), many=True).data,
                         'documents': DocumentSerializer(question.documents.all(), many=True).data,
                         'draft': AnswerSerializer(answer).data if answer else None,
                         'ai_available': ai_assistance.available(), 'ai_assistance_consent': question.ai_assistance_consent,
                         'dossier_measurements': question.shared_snapshot.get('measures', []),
                         'dossier_documents': [{'index': index, 'text': row.get('text', 'Document'), 'size': row.get('size')}
                            for index, row in enumerate(question.shared_snapshot.get('documents', []))]})

    @extend_schema(parameters=[OpenApiParameter('index', OpenApiTypes.INT, OpenApiParameter.PATH)],
                   responses={(200, 'application/octet-stream'): OpenApiTypes.BINARY})
    @action(detail=True, methods=['get'], url_path=r'snapshot-documents/(?P<index>\d+)')
    @transaction.atomic
    def snapshot_document(self, request, pk=None, index=None):
        import io
        question = get_object_or_404(self.get_queryset().select_for_update(of=('self',)), pk=pk)
        services.specialist_access(question, request.user)
        rows = question.shared_snapshot.get('documents', [])
        if int(index) >= len(rows):
            raise NotFound()
        name, content = document_content(rows[int(index)])
        return FileResponse(io.BytesIO(content), as_attachment=True, filename=name)

    @extend_schema(request=AITranslationSerializer, responses=OpenApiTypes.OBJECT)
    @action(detail=True, methods=['post'], throttle_classes=[ScopedRateThrottle], throttle_scope='ai')
    def translate(self, request, pk=None):
        from knowledge.serializers import check_anonymized
        from .dossier_submission import Conflict
        question = self.get_object()
        services.specialist_access(question, request.user)
        if not question.ai_assistance_consent or question.status == 'closed':
            raise PermissionDenied('Assistance IA non autorisée pour cette demande.')
        serializer = AITranslationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        check_anonymized('', values['text'], values['anonymized'])
        proposal = ai_assistance.translate(values['text'], values['language'])
        # Recheck after the external call: consent/assignment may have changed.
        with transaction.atomic():
            latest = Question.objects.select_for_update().get(pk=question.pk)
            services.specialist_access(latest, request.user)
            if not latest.ai_assistance_consent or latest.status == 'closed' or latest.revision != question.revision:
                raise Conflict('La demande a changé. Actualisez avant de réutiliser la proposition.')
            WorkflowEvent.objects.create(question=latest, actor=request.user, action='ai_proposal', status=latest.status)
        return Response({'text': proposal, 'language': values['language'], 'requires_validation': True, 'source_revision': question.revision})

    @extend_schema(parameters=[OpenApiParameter('document_id', OpenApiTypes.UUID, OpenApiParameter.PATH)],
                   responses={(200, 'application/octet-stream'): OpenApiTypes.BINARY})
    @action(detail=True, methods=['get'], url_path=r'documents/(?P<document_id>[^/.]+)')
    @transaction.atomic
    def document(self, request, pk=None, document_id=None):
        question = get_object_or_404(self.get_queryset().select_for_update(of=('self',)), pk=pk)
        services.specialist_access(question, request.user)
        try:
            document = question.documents.filter(pk=document_id).first()
        except (ValueError, DjangoValidationError):
            document = None
        if not document:
            raise NotFound()
        try:
            stream = document.file.open('rb')
        except FileNotFoundError:
            raise NotFound('Fichier indisponible.') from None
        return FileResponse(stream, as_attachment=True, filename=f'{document.pk}{Path(document.file.name).suffix}')

    @extend_schema(responses=FAQSourceSerializer)
    @action(detail=True, methods=['get'], url_path='faq-source')
    def faq_source(self, request, pk=None):
        question = self.get_object()
        answer = question.answers.filter(revision=question.revision, validated_at__isnull=False).first()
        if not question.consent or not answer:
            raise NotFound('Aucune source validée actuelle.')
        return Response({'source': answer.pk, 'revision': answer.revision, 'language': answer.language})
