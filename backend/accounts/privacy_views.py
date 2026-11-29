import base64
from django.db import transaction
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.utils import timezone
from rest_framework import serializers
from rest_framework.generics import GenericAPIView
from rest_framework.response import Response
from rest_framework.exceptions import ValidationError
from rest_framework.throttling import ScopedRateThrottle
from drf_spectacular.utils import extend_schema, OpenApiTypes
from .models import User
from .permissions import IsPatient
from .serializers import UserSerializer, PRIVACY_NOTICE_VERSION, MessageSerializer
from .lifecycle import close_account, revoke_sessions
from .authentication import require_active


class NoticeSerializer(serializers.Serializer):
    accepted = serializers.BooleanField()
    version = serializers.CharField(max_length=40)


class DeleteAccountSerializer(serializers.Serializer):
    password = serializers.CharField(write_only=True, trim_whitespace=False)
    confirmation = serializers.CharField()


class PasswordChangeSerializer(serializers.Serializer):
    current_password = serializers.CharField(write_only=True, trim_whitespace=False)
    new_password = serializers.CharField(write_only=True, trim_whitespace=False)


class PatientAccountView(GenericAPIView):
    permission_classes = [IsPatient]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'auth'


class PrivacyView(PatientAccountView):
    serializer_class = NoticeSerializer

    @extend_schema(responses=OpenApiTypes.OBJECT)
    def get(self, request):
        from questions.models import Question
        return Response({'account': UserSerializer(request.user).data,
            'current_notice_version': PRIVACY_NOTICE_VERSION,
            'contact': 'Youssef.ISSAM@emines.um6p.ma', 'retention_years_after_closure': 4,
            'shared_questions': Question.objects.filter(patient=request.user, consent=True).count(),
            'question_count': Question.objects.filter(patient=request.user).count()})

    @extend_schema(responses=UserSerializer)
    @transaction.atomic
    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        if not values['accepted'] or values['version'] != PRIVACY_NOTICE_VERSION:
            raise ValidationError('Accord explicite sur la version courante requis.')
        user = User.objects.select_for_update().get(pk=request.user.pk)
        require_active(user)
        if user.privacy_notice_version != PRIVACY_NOTICE_VERSION or not user.privacy_notice_accepted_at:
            user.privacy_notice_version = PRIVACY_NOTICE_VERSION
            user.privacy_notice_accepted_at = timezone.now()
            user.save(update_fields=['privacy_notice_version', 'privacy_notice_accepted_at'])
        return Response(UserSerializer(user).data)


class DeleteAccountView(PatientAccountView):
    serializer_class = DeleteAccountSerializer

    @extend_schema(responses=OpenApiTypes.OBJECT)
    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = close_account(request.user.pk, **serializer.validated_data)
        return Response({'detail': 'Compte fermé, accès révoqués et purge planifiée.',
            'deleted_at': user.deleted_at, 'purge_after': user.purge_after})


class ChangePasswordView(PatientAccountView):
    serializer_class = PasswordChangeSerializer

    @extend_schema(responses=MessageSerializer)
    @transaction.atomic
    def post(self, request):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        user = User.objects.select_for_update().get(pk=request.user.pk)
        require_active(user)
        if not user.check_password(values['current_password']):
            raise ValidationError({'current_password': 'Mot de passe actuel incorrect.'})
        if user.check_password(values['new_password']):
            raise ValidationError({'new_password': 'Choisissez un nouveau mot de passe différent.'})
        try:
            validate_password(values['new_password'], user)
        except DjangoValidationError as exc:
            raise ValidationError({'new_password': exc.messages})
        user.set_password(values['new_password'])
        user.save(update_fields=['password'])
        revoke_sessions(user)
        return Response({'detail': 'Mot de passe modifié. Reconnectez-vous sur vos appareils.'})


class DataExportView(PatientAccountView):
    serializer_class = UserSerializer

    @extend_schema(responses=OpenApiTypes.OBJECT)
    @transaction.atomic
    def get(self, request):
        from medical.dossier import DossierView
        from medical.models import PatientProfile, Measurement, Treatment, Reminder, Document
        from medical.serializers import MeasurementSerializer, TreatmentSerializer, ReminderSerializer, DocumentSerializer
        from questions.models import Question, PrivateMessage
        from questions.serializers import QuestionSerializer, PrivateMessageSerializer
        user = User.objects.select_for_update().get(pk=request.user.pk)
        require_active(user)
        profile, _ = PatientProfile.objects.get_or_create(user=user)
        result = {'format': 'medisuivi-personal-export-v1', 'exported_at': timezone.now(),
            'account': UserSerializer(user).data, 'dossier': DossierView().snapshot(user, profile),
            'questions': QuestionSerializer(Question.objects.filter(patient=user).prefetch_related('events', 'answers'), many=True, context={'request': request}).data}
        result['private_messages'] = [
            {'question_id': str(message.question_id), **PrivateMessageSerializer(message).data}
            for message in PrivateMessage.objects.filter(question__patient=user)
        ]
        for key, model, cls in [('measurements', Measurement, MeasurementSerializer),
                               ('treatments', Treatment, TreatmentSerializer), ('reminders', Reminder, ReminderSerializer),
                               ('documents', Document, DocumentSerializer)]:
            result[key] = cls(model.objects.filter(patient=user), many=True, context={'request': request}).data
        files = []
        total = 0
        for document in Document.objects.filter(patient=user):
            try:
                with document.file.open('rb') as source:
                    content = source.read(10 * 1024 * 1024 + 1)
            except OSError:
                raise ValidationError('Un document est indisponible. Contactez le support avant de fermer votre compte.')
            total += len(content)
            if len(content) > 10 * 1024 * 1024 or total > 64 * 1024 * 1024:
                raise ValidationError('Export trop volumineux. Téléchargez les documents séparément avant de fermer votre compte.')
            files.append({'id': str(document.pk), 'label': document.label, 'content_base64': base64.b64encode(content).decode('ascii')})
        result['document_files'] = files
        response = Response(result)
        response['Cache-Control'] = 'no-store, private'
        response['Content-Disposition'] = 'attachment; filename="medisuivi-donnees.json"'
        return response


class RevokeSharingView(PatientAccountView):
    serializer_class = MessageSerializer

    @extend_schema(request=None, responses=OpenApiTypes.OBJECT)
    @transaction.atomic
    def post(self, request):
        from questions.models import Question, WorkflowEvent
        user = User.objects.select_for_update().get(pk=request.user.pk)
        require_active(user)
        count = 0
        for question in Question.objects.select_for_update().filter(patient=user, consent=True).order_by('pk'):
            question.consent = False
            question.ai_assistance_consent = False
            question.revoked_at = timezone.now()
            question.revision += 1
            question.save()
            WorkflowEvent.objects.create(question=question, actor=user, action='revoke', status=question.status)
            count += 1
        return Response({'revoked': count})
