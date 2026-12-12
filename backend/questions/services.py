from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied, ValidationError
from accounts.models import User
from medical.models import Disease
from .models import Question, Answer, Assignment, WorkflowEvent


def specialist_access(question, actor):
    if (actor.role != 'specialist' or not actor.professional_verified or not actor.is_active or
        not question.consent or question.specialist_id != actor.pk or
        question.status not in ['assigned', 'review', 'answered', 'closed']):
        raise PermissionDenied('Demande non attribuée ou consentement absent.')


def patient_access(question, actor):
    if actor.role != 'patient' or question.patient_id != actor.pk:
        raise PermissionDenied('Demande non autorisée.')


def record(question, actor, action, detail=''):
    question.save()
    WorkflowEvent.objects.create(question=question, actor=actor, action=action, status=question.status, detail=detail)


def available_specialists():
    return User.objects.filter(role='specialist', is_active=True, email_verified=True,
                               professional_verified=True, available=True)


@transaction.atomic
def moderate(question_id, actor, operation, detail='', specialist_id=None, disease_id=None,
             expected_revision=None, specialty=None):
    q = Question.objects.select_for_update().get(pk=question_id)
    if actor.role != 'moderator':
        raise PermissionDenied()
    if expected_revision is not None and q.revision != expected_revision:
        raise ValidationError('La demande a changé. Actualisez avant de continuer.')
    if q.status in ['rejected', 'answered', 'closed'] or not q.consent:
        raise ValidationError('Demande terminale ou consentement révoqué.')
    if operation in ['clarify', 'reject']:
        if not detail.strip():
            raise ValidationError('Motif requis.')
        q.status = 'clarification' if operation == 'clarify' else 'rejected'
        q.specialist = None
        q.revision += 1
    elif operation == 'assign':
        specialist = available_specialists().filter(pk=specialist_id).first()
        if not specialist:
            raise ValidationError('Spécialiste vérifié et disponible requis.')
        q.specialist = specialist
        q.status = 'assigned'
        q.revision += 1
        Assignment.objects.create(question=q, specialist=specialist, moderator=actor)
        detail = ''
    elif operation == 'broadcast':
        if not q.specialty_sharing_consent:
            raise ValidationError('Le patient doit autoriser le partage à une spécialité.')
        recipients = list(available_specialists().filter(specialty__iexact=specialty)) if specialty else []
        if not recipients:
            raise ValidationError('Aucun médecin vérifié et disponible dans cette spécialité.')
        q.recipients.set(recipients)
        q.specialist = None
        q.status = 'broadcast'
        q.revision += 1
        detail = recipients[0].specialty
    elif operation == 'categorize':
        disease = Disease.objects.filter(pk=disease_id).first()
        if not disease:
            raise ValidationError('Maladie inconnue.')
        if q.measurements.exclude(disease=disease).exists():
            raise ValidationError('La catégorie doit rester compatible avec les mesures jointes.')
        if any(row.get('disease', 'Diabète') != disease.name_fr for row in q.shared_snapshot.get('measures', [])):
            raise ValidationError('La catégorie doit rester compatible avec les mesures partagées du dossier.')
        q.disease = disease
        q.specialist = None
        q.revision += 1
        q.status = 'submitted'
        detail = ''
    else:
        raise ValidationError('Action inconnue.')
    if operation != 'broadcast' and q.recipients.exists():
        q.recipients.clear()
    record(q, actor, operation, detail)
    return q


@transaction.atomic
def claim(question_id, actor, expected_revision):
    q = Question.objects.select_for_update().get(pk=question_id)
    if q.status != 'broadcast' or q.revision != expected_revision:
        raise ValidationError('La question a changé ou a déjà été prise en charge.')
    if (not q.consent or not q.specialty_sharing_consent
            or not q.recipients.filter(pk=actor.pk).exists()
            or not available_specialists().filter(pk=actor.pk).exists()):
        raise PermissionDenied()
    broadcast = q.events.filter(action='broadcast').last()
    q.specialist = actor
    q.status = 'assigned'
    q.revision += 1
    q.recipients.clear()
    Assignment.objects.create(question=q, specialist=actor, moderator_id=broadcast.actor_id)
    record(q, actor, 'claim')
    return q


@transaction.atomic
def clarify(question_id, actor, text):
    q = Question.objects.select_for_update().get(pk=question_id)
    patient_access(q, actor)
    if q.status != 'clarification' or not q.consent or not text.strip():
        raise ValidationError('Précision non autorisée.')
    combined = f'{q.text}\nPrécision : {text.strip()}'
    if len(combined) > 4000:
        raise ValidationError('Question limitée à 4000 caractères au total.')
    q.text = combined
    q.status = 'submitted'
    record(q, actor, 'clarify')
    return q


@transaction.atomic
def revoke(question_id, actor):
    q = Question.objects.select_for_update().get(pk=question_id)
    patient_access(q, actor)
    if q.consent:
        q.consent = False
        q.revoked_at = timezone.now()
        q.revision += 1
        q.recipients.clear()
        record(q, actor, 'revoke')
    return q


@transaction.atomic
def close(question_id, actor):
    q = Question.objects.select_for_update().get(pk=question_id)
    patient_access(q, actor)
    if q.status != 'answered':
        raise ValidationError('Seule une demande répondue peut être clôturée.')
    q.status = 'closed'
    record(q, actor, 'close')
    return q


@transaction.atomic
def draft(question_id, actor, text, language, expected_revision=None):
    q = Question.objects.select_for_update().get(pk=question_id)
    specialist_access(q, actor)
    if expected_revision is not None and q.revision != expected_revision:
        raise ValidationError('La demande a changé. Actualisez et relisez votre texte avant de continuer.')
    if q.status == 'closed' or not text.strip() or language not in ['fr', 'ar']:
        raise ValidationError('Brouillon non autorisé.')
    q.revision += 1
    q.status = 'review'
    Answer.objects.create(question=q, specialist=actor, revision=q.revision, text=text.strip(), language=language)
    record(q, actor, 'draft')
    return q


@transaction.atomic
def validate_answer(question_id, actor, revision, text):
    q = Question.objects.select_for_update().get(pk=question_id)
    specialist_access(q, actor)
    answer = q.answers.filter(revision=q.revision, specialist=actor).first()
    if q.status != 'review' or q.revision != revision or not answer or answer.text != text:
        raise ValidationError('La version a changé : relisez le texte exact.')
    answer.validated_at = timezone.now()
    answer.validated_by = actor
    answer.save(update_fields=['validated_at', 'validated_by'])
    q.status = 'answered'
    record(q, actor, 'validate')
    return q
