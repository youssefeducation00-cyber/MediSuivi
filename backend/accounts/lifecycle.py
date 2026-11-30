"""Patient account closure and retention. No purge without an explicit command."""
import uuid
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from django.core.files.storage import default_storage
from rest_framework.exceptions import ValidationError
from rest_framework_simplejwt.token_blacklist.models import OutstandingToken, BlacklistedToken
from .models import User, LoginChallenge, PendingFileDeletion


def revoke_sessions(user):
    for token in OutstandingToken.objects.filter(user=user):
        BlacklistedToken.objects.get_or_create(token=token)
    LoginChallenge.objects.filter(user=user, consumed=False).update(consumed=True)


def retention_deadline(at):
    try:
        return at.replace(year=at.year + 4)
    except ValueError:
        return at.replace(year=at.year + 4, day=28)


@transaction.atomic
def close_account(user_id, password, confirmation):
    from questions.models import Question, WorkflowEvent
    from medical.models import Reminder, DossierCollection
    user = User.objects.select_for_update().get(pk=user_id)
    if user.role != 'patient' or user.is_staff or user.is_superuser:
        raise ValidationError('Seul un compte patient peut être supprimé ici.')
    if confirmation != 'SUPPRIMER' or not user.check_password(password):
        raise ValidationError('Mot de passe ou confirmation incorrecte.')
    if user.deleted_at:
        return user
    now = timezone.now()
    # Serialize against medical transitions before revoking all future access.
    for q in Question.objects.select_for_update().filter(patient=user).order_by('pk'):
        q.consent = False
        q.ai_assistance_consent = False
        q.revoked_at = now
        q.status = 'closed'
        q.revision += 1
        q.save()
        WorkflowEvent.objects.create(question=q, actor=user, action='account_closed', status='closed')
    Reminder.objects.filter(patient=user).update(enabled=False)
    reminders = DossierCollection.objects.filter(patient=user, key='reminders').first()
    if reminders:
        reminders.records = [{**r, 'enabled': False} for r in reminders.records]
        reminders.save(update_fields=['records'])
    user.deleted_at = now
    user.purge_after = retention_deadline(now)
    user.is_active = False
    user.available = False
    user.save(update_fields=['deleted_at', 'purge_after', 'is_active', 'available'])
    revoke_sessions(user)
    return user


@transaction.atomic
def purge_account(user_id, now=None):
    from medical.models import (PatientProfile, PatientDisease, DossierCollection, HealthHistory,
                                Treatment, Reminder, Measurement, Document)
    from questions.models import Question, Answer, WorkflowEvent, NotificationReceipt, PrivateMessage
    from knowledge.models import FAQEntry
    now = now or timezone.now()
    user = User.objects.select_for_update().get(pk=user_id)
    if user.role != 'patient' or not user.deleted_at or not user.purge_after or user.purge_after > now or user.purged_at:
        return False
    questions = Question.objects.filter(patient=user)
    # Already anonymized published FAQ is independent from the private dossier.
    FAQEntry.objects.filter(source__question__patient=user).filter(Q(published_at__isnull=True) | Q(anonymized=False)).delete()
    NotificationReceipt.objects.filter(patient=user).delete()
    PrivateMessage.objects.filter(question__patient=user).delete()
    Answer.objects.filter(question__patient=user).update(text='', translations={})
    WorkflowEvent.objects.filter(question__patient=user).update(detail='')
    WorkflowEvent.objects.filter(actor=user).update(detail='')
    questions.update(text='', shared_snapshot={}, submission_fingerprint='', consent=False,
                     ai_assistance_consent=False, specialist=None, status='closed')
    for document in Document.objects.filter(patient=user):
        if document.file.name:
            PendingFileDeletion.objects.get_or_create(name=document.file.name)
    Document.objects.filter(patient=user).delete()
    Reminder.objects.filter(patient=user).delete()
    Treatment.objects.filter(patient=user).delete()
    Measurement.objects.filter(patient=user).delete()
    HealthHistory.objects.filter(patient=user).delete()
    PatientDisease.objects.filter(patient=user).delete()
    DossierCollection.objects.filter(patient=user).delete()
    PatientProfile.objects.filter(user=user).delete()
    LoginChallenge.objects.filter(user=user).delete()
    OutstandingToken.objects.filter(user=user).delete()
    user.email = f'erased-{uuid.uuid4().hex}@deleted.invalid'
    user.first_name = user.last_name = user.phone = ''
    user.specialty = user.professional_number = user.privacy_notice_version = ''
    user.privacy_notice_accepted_at = None
    user.email_verified = False
    user.is_active = False
    user.purged_at = now
    user.set_unusable_password()
    user.save()
    return True


def delete_pending_files():
    # Persistent queue makes storage failures retryable on the next run.
    removed = 0
    for item in PendingFileDeletion.objects.order_by('pk').iterator():
        default_storage.delete(item.name)
        item.delete()
        removed += 1
    return removed
