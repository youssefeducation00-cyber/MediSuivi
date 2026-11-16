from django.db import transaction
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
from .models import Question, WorkflowEvent
from .serializers import (QuestionSerializer, CreateQuestionSerializer, ModerateSerializer, ClarifySerializer,
                          DraftSerializer, ValidateAnswerSerializer, EmptySerializer, ContextSerializer, AnswerSerializer, FAQSourceSerializer, AITranslationSerializer)
from . import services
from .dossier_submission import DossierSubmissionSerializer, document_content
from . import ai_assistance


@extend_schema_view(
    moderate=extend_schema(responses=QuestionSerializer),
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

    def get_queryset(self):
        if getattr(self, 'swagger_fake_view', False):
            return self.queryset.none()
        user = self.request.user
        queryset = self.queryset.prefetch_related('events', 'answers')
        if user.role == 'patient':
            queryset = queryset.filter(patient=user)
        elif user.role == 'specialist':
            if not user.professional_verified:
                return queryset.none()
            queryset = queryset.filter(specialist=user, consent=True, status__in=['assigned', 'review', 'answered', 'closed'])
        elif user.role != 'moderator':
            return queryset.none()
        state = self.request.query_params.get('status')
        return queryset.filter(status=state) if state else queryset

    def get_permissions(self):
        role_permissions = {'create': IsPatient, 'submit_dossier': IsPatient, 'notifications': IsPatient, 'translate': IsSpecialist, 'snapshot_document': IsSpecialist, 'moderate': IsModerator, 'clarify': IsPatient,
                            'revoke': IsPatient, 'close': IsPatient, 'draft': IsSpecialist,
                            'validate_answer': IsSpecialist, 'context': IsSpecialist, 'document': IsSpecialist,
                            'faq_source': IsModerator}
        if self.action in role_permissions:
            return [role_permissions[self.action]()]
        return super().get_permissions()

    def get_serializer_class(self):
        return {'create': CreateQuestionSerializer, 'moderate': ModerateSerializer, 'clarify': ClarifySerializer,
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
        return Response({'results': [{'id': event.pk, 'question_id': str(event.question_id),
            'action': event.action, 'status': event.status, 'created_at': event.created_at,
            'detail': event.detail if event.action in ['clarify', 'reject'] else ''} for event in events], 'next': None})

    def transition(self, request, service):
        question = self.get_object()
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        question = service(question.pk, request.user, **serializer.validated_data)
        return Response(QuestionSerializer(question, context=self.get_serializer_context()).data)

    @action(detail=True, methods=['post'])
    def moderate(self, request, pk=None):
        return self.transition(request, services.moderate)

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
        question = get_object_or_404(self.get_queryset().select_for_update(), pk=pk)
        services.specialist_access(question, request.user)
        answer = question.answers.filter(revision=question.revision, specialist=request.user).first()
        return Response({'measurements': MeasurementSerializer(question.measurements.all(), many=True).data,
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
        question = get_object_or_404(self.get_queryset().select_for_update(), pk=pk)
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
        question = get_object_or_404(self.get_queryset().select_for_update(), pk=pk)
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
