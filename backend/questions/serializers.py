from django.db import transaction
from django.utils import timezone
from rest_framework import serializers
from drf_spectacular.utils import extend_schema_field
from medical.models import Measurement, Document, PatientDisease
from medical.serializers import MeasurementSerializer, DocumentSerializer
from .models import Question, Answer, WorkflowEvent


class EventSerializer(serializers.ModelSerializer):
    is_mine = serializers.SerializerMethodField()

    @extend_schema_field(serializers.BooleanField())
    def get_is_mine(self, obj):
        request = self.context.get('request')
        return bool(request and obj.actor_id == request.user.pk)

    class Meta:
        model = WorkflowEvent
        fields = ['id', 'action', 'status', 'detail', 'created_at', 'is_mine']


class AnswerSerializer(serializers.ModelSerializer):
    class Meta:
        model = Answer
        fields = ['id', 'revision', 'text', 'language', 'validated_at']


class SuspensionSerializer(serializers.Serializer):
    detail = serializers.CharField(max_length=4000)


class QuestionSerializer(serializers.ModelSerializer):
    events = EventSerializer(many=True, read_only=True)
    approved = serializers.SerializerMethodField()
    patient_active = serializers.SerializerMethodField()
    patient_question_count = serializers.SerializerMethodField()

    class Meta:
        model = Question
        fields = ['id', 'text', 'disease', 'language', 'status', 'consent', 'specialty_sharing_consent', 'revision', 'created_at', 'updated_at', 'events', 'approved', 'patient_active', 'patient_question_count']
        read_only_fields = fields

    @extend_schema_field(serializers.IntegerField(allow_null=True))
    def get_patient_question_count(self, obj):
        if self.context['request'].user.role != 'moderator':
            return None
        return getattr(obj, 'patient_question_total', None) if hasattr(obj, 'patient_question_total') else obj.patient.questions.count()

    @extend_schema_field(serializers.BooleanField(allow_null=True))
    def get_patient_active(self, obj):
        return obj.patient.is_active if self.context['request'].user.role == 'moderator' else None

    @extend_schema_field(AnswerSerializer(allow_null=True))
    def get_approved(self, obj):
        # Moderators never receive medical answers; revoked consent hides every answer.
        if self.context['request'].user.role == 'moderator' or not obj.consent:
            return None
        answer = obj.answers.filter(revision=obj.revision, validated_at__isnull=False, specialist=obj.specialist).first()
        language = self.context['request'].query_params.get('language')
        if language and answer and answer.language != language:
            return None
        return AnswerSerializer(answer).data if answer else None


class CreateQuestionSerializer(serializers.ModelSerializer):
    measurements = serializers.PrimaryKeyRelatedField(many=True, queryset=Measurement.objects.all(), required=False)
    documents = serializers.PrimaryKeyRelatedField(many=True, queryset=Document.objects.all(), required=False)
    consent = serializers.BooleanField(required=True)

    class Meta:
        model = Question
        fields = ['id', 'text', 'disease', 'language', 'consent', 'measurements', 'documents']
        read_only_fields = ['id']

    def validate(self, attrs):
        patient = self.context['request'].user
        if not attrs['consent']:
            raise serializers.ValidationError('Consentement explicite requis.')
        if not PatientDisease.objects.filter(patient=patient, disease=attrs['disease'], active=True).exists():
            raise serializers.ValidationError('Maladie non associée.')
        for measure in attrs.get('measurements', []):
            if measure.patient_id != patient.pk or measure.disease_id != attrs['disease'].pk:
                raise serializers.ValidationError('Mesure non autorisée ou incompatible.')
        for document in attrs.get('documents', []):
            if document.patient_id != patient.pk:
                raise serializers.ValidationError('Document non autorisé.')
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        measurements = validated_data.pop('measurements', [])
        documents = validated_data.pop('documents', [])
        locked_documents = list(Document.objects.select_for_update().filter(pk__in=[d.pk for d in documents]).order_by('pk'))
        if len(locked_documents) != len({d.pk for d in documents}):
            raise serializers.ValidationError('Un document sélectionné a été supprimé. Actualisez la demande.')
        question = Question.objects.create(**validated_data, consent_at=timezone.now())
        question.measurements.set(measurements)
        question.documents.set(locked_documents)
        WorkflowEvent.objects.create(question=question, actor=question.patient, action='submit', status=question.status)
        return question


class ModerateSerializer(serializers.Serializer):
    expected_revision = serializers.IntegerField(required=False, min_value=0)
    operation = serializers.ChoiceField(choices=['clarify', 'reject', 'assign', 'categorize', 'broadcast'])
    detail = serializers.CharField(max_length=4000, required=False, default='')
    specialist_id = serializers.IntegerField(required=False, min_value=1)
    disease_id = serializers.IntegerField(required=False, min_value=1)
    specialty = serializers.CharField(required=False, max_length=120)


class ClaimSerializer(serializers.Serializer):
    expected_revision = serializers.IntegerField(min_value=0)


class ClarifySerializer(serializers.Serializer):
    text = serializers.CharField(max_length=4000)


class DraftSerializer(serializers.Serializer):
    expected_revision = serializers.IntegerField(required=False, min_value=0)
    text = serializers.CharField(max_length=12000)
    language = serializers.ChoiceField(choices=['fr', 'ar'])


class ValidateAnswerSerializer(serializers.Serializer):
    revision = serializers.IntegerField(min_value=1)
    text = serializers.CharField(max_length=12000, trim_whitespace=False)


class EmptySerializer(serializers.Serializer):
    pass


class AITranslationSerializer(serializers.Serializer):
    text = serializers.CharField(max_length=12000)
    language = serializers.ChoiceField(choices=['fr', 'ar'])
    anonymized = serializers.BooleanField()


class FAQSourceSerializer(serializers.Serializer):
    source = serializers.IntegerField(read_only=True)
    revision = serializers.IntegerField(read_only=True)
    language = serializers.CharField(read_only=True)


class ContextSerializer(serializers.Serializer):
    measurements = MeasurementSerializer(many=True, read_only=True)
    documents = DocumentSerializer(many=True, read_only=True)
    draft = AnswerSerializer(read_only=True, allow_null=True)
    patient_context = serializers.DictField(read_only=True)
    dossier_measurements = serializers.ListField(child=serializers.DictField(), read_only=True)
    dossier_documents = serializers.ListField(child=serializers.DictField(), read_only=True)
    ai_available = serializers.BooleanField(read_only=True)
    ai_assistance_consent = serializers.BooleanField(read_only=True)


class ReadNotificationsSerializer(serializers.Serializer):
    ids = serializers.ListField(child=serializers.IntegerField(min_value=1), max_length=200, allow_empty=False)


class PrivateMessageInput(serializers.Serializer):
    text = serializers.CharField(max_length=4000)


class PrivateMessageSerializer(PrivateMessageInput):
    id = serializers.IntegerField(read_only=True)
    sender_role = serializers.ChoiceField(choices=['patient', 'specialist'], read_only=True)
    created_at = serializers.DateTimeField(read_only=True)


class PrivateMessagePage(serializers.Serializer):
    answer = AnswerSerializer(read_only=True)
    count = serializers.IntegerField()
    next = serializers.URLField(allow_null=True)
    previous = serializers.URLField(allow_null=True)
    read_only = serializers.BooleanField()
    results = PrivateMessageSerializer(many=True)

class MessageTranslationInput(serializers.Serializer):
    message_id = serializers.IntegerField(min_value=1, required=False)
    revision = serializers.IntegerField(min_value=0, required=False)
    language = serializers.ChoiceField(choices=['fr', 'ar'])

    def validate(self, attrs):
        if ('message_id' in attrs) == ('revision' in attrs):
            raise serializers.ValidationError('Indiquez un message ou une version de réponse.')
        return attrs


class MessageTranslationOutput(serializers.Serializer):
    text = serializers.CharField(allow_blank=True)
    language = serializers.ChoiceField(choices=['fr', 'ar'])


class SendAnswerInput(serializers.Serializer):
    expected_revision = serializers.IntegerField(min_value=0)
    text = serializers.CharField(max_length=12000)
