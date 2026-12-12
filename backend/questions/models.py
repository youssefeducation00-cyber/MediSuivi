import uuid
from django.conf import settings
from django.db import models


class Question(models.Model):
    class Status(models.TextChoices):
        SUBMITTED = 'submitted', 'Soumise'
        CLARIFICATION = 'clarification', 'À préciser'
        REJECTED = 'rejected', 'Rejetée'
        BROADCAST = 'broadcast', 'Transmise à la spécialité'
        ASSIGNED = 'assigned', 'Affectée'
        REVIEW = 'review', 'En validation'
        ANSWERED = 'answered', 'Répondue'
        CLOSED = 'closed', 'Clôturée'

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='questions')
    disease = models.ForeignKey('medical.Disease', on_delete=models.PROTECT)
    text = models.TextField(max_length=4000)
    language = models.CharField(max_length=2, choices=[('fr', 'Français'), ('ar', 'Arabe')], default='fr')
    consent = models.BooleanField(default=False)
    ai_assistance_consent = models.BooleanField(default=False)
    specialty_sharing_consent = models.BooleanField(default=False)
    consent_at = models.DateTimeField(null=True)
    revoked_at = models.DateTimeField(null=True)
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.SUBMITTED, db_index=True)
    specialist = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='assigned_questions', null=True)
    recipients = models.ManyToManyField(settings.AUTH_USER_MODEL, blank=True, related_name='+')
    revision = models.PositiveIntegerField(default=0)
    measurements = models.ManyToManyField('medical.Measurement', blank=True)
    documents = models.ManyToManyField('medical.Document', blank=True)
    shared_snapshot = models.JSONField(default=dict, blank=True)
    client_request_id = models.UUIDField(null=True, blank=True)
    submission_fingerprint = models.CharField(max_length=64, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['-created_at']
        constraints = [models.UniqueConstraint(fields=['patient', 'client_request_id'], name='unique_patient_submission')]
        indexes = [models.Index(fields=['patient', 'status']), models.Index(fields=['specialist', 'status'])]


class Assignment(models.Model):
    question = models.ForeignKey(Question, on_delete=models.PROTECT, related_name='assignments')
    specialist = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='+')
    moderator = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='+')
    created_at = models.DateTimeField(auto_now_add=True)


class Answer(models.Model):
    translations = models.JSONField(default=dict, blank=True)
    question = models.ForeignKey(Question, on_delete=models.PROTECT, related_name='answers')
    specialist = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    revision = models.PositiveIntegerField()
    text = models.TextField(max_length=12000)
    language = models.CharField(max_length=2, choices=[('fr', 'Français'), ('ar', 'Arabe')])
    created_at = models.DateTimeField(auto_now_add=True)
    validated_at = models.DateTimeField(null=True)
    validated_by = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, null=True, related_name='+')

    class Meta:
        constraints = [models.UniqueConstraint(fields=['question', 'revision'], name='unique_answer_revision')]


class WorkflowEvent(models.Model):
    question = models.ForeignKey(Question, on_delete=models.PROTECT, related_name='events')
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT)
    action = models.CharField(max_length=30)
    status = models.CharField(max_length=20)
    detail = models.TextField(blank=True, max_length=4000)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['created_at', 'pk']


class NotificationReceipt(models.Model):
    patient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    event = models.ForeignKey(WorkflowEvent, on_delete=models.CASCADE)
    read_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=['patient', 'event'], name='unique_patient_notification_receipt')]


class ModerationReceipt(models.Model):
    moderator = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='moderation_receipts')
    question = models.ForeignKey(Question, on_delete=models.CASCADE, related_name='moderation_receipts')
    question_updated_at = models.DateTimeField()
    consulted_at = models.DateTimeField(auto_now=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=['moderator', 'question'], name='unique_moderator_question_receipt')]


class PrivateMessage(models.Model):
    translations = models.JSONField(default=dict, blank=True)
    question = models.ForeignKey(Question, on_delete=models.CASCADE, related_name='private_messages')
    specialist = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.PROTECT, related_name='+')
    sender_role = models.CharField(max_length=10, choices=[('patient', 'Patient'), ('specialist', 'Médecin')])
    text = models.TextField(max_length=4000)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-pk']
