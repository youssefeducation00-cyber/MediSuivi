import base64
import tempfile
from datetime import timedelta, datetime, timezone as dt_timezone
from io import StringIO
from unittest.mock import patch
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management import call_command
from django.test import override_settings
from django.utils import timezone
from rest_framework.test import APITestCase
from rest_framework_simplejwt.tokens import RefreshToken
from accounts.models import User, PendingFileDeletion
from accounts.lifecycle import close_account, purge_account, delete_pending_files, retention_deadline
from accounts.serializers import PRIVACY_NOTICE_VERSION
from medical.models import PatientProfile, PatientDisease, Disease, DossierCollection, Document, Reminder
from questions.models import Question, Answer, WorkflowEvent, NotificationReceipt
from knowledge.models import FAQEntry


class AccountLifecycleTests(APITestCase):
    def setUp(self):
        cache.clear()
        self.media = tempfile.TemporaryDirectory()
        self.addCleanup(self.media.cleanup)
        self.settings_override = override_settings(MEDIA_ROOT=self.media.name)
        self.settings_override.enable()
        self.addCleanup(self.settings_override.disable)
        self.password = 'Original-long-password-843!'
        self.patient = User.objects.create_user('lifecycle@example.test', self.password, email_verified=True)
        self.other = User.objects.create_user('other-life@example.test', self.password, email_verified=True)
        self.doctor = User.objects.create_user('doctor-life@example.test', self.password, role='specialist', email_verified=True, professional_verified=True)
        self.disease = Disease.objects.get(code='diabetes')
        PatientProfile.objects.create(user=self.patient, full_name='Private Patient')
        PatientDisease.objects.create(patient=self.patient, disease=self.disease)
        self.question = Question.objects.create(patient=self.patient, disease=self.disease, text='Patient private question',
            consent=True, ai_assistance_consent=True, specialist=self.doctor, status='assigned', shared_snapshot={'measures': [{'note': 'Sensitive snapshot'}]})
        self.answer = Answer.objects.create(question=self.question, specialist=self.doctor, revision=0, text='PRIVATE DRAFT', language='fr')
        self.event = WorkflowEvent.objects.create(question=self.question, actor=self.doctor, action='assign', status='assigned', detail='Private event')
        self.document = Document.objects.create(patient=self.patient, label='Private file', kind='report', file=SimpleUploadedFile('report.pdf', b'%PDF-private'))
        self.question.documents.add(self.document)
        DossierCollection.objects.create(patient=self.patient, key='documents', records=[{'text': 'Owned file'}])
        DossierCollection.objects.create(patient=self.other, key='documents', records=[{'text': 'OTHER PATIENT SECRET'}])
        self.client.force_authenticate(self.patient)

    def post(self, path, values):
        return self.client.post('/api/v1/' + path + '/', values, format='json')

    def test_closure_reauthenticates_revokes_shares_and_existing_tokens(self):
        refresh = RefreshToken.for_user(self.patient)
        token = str(refresh.access_token)
        wrong = self.post('auth/delete-account', {'password': 'incorrect', 'confirmation': 'SUPPRIMER'})
        self.assertEqual(wrong.status_code, 400)
        self.patient.refresh_from_db()
        self.assertTrue(self.patient.is_active)
        response = self.post('auth/delete-account', {'password': self.password, 'confirmation': 'SUPPRIMER'})
        self.assertEqual(response.status_code, 200, response.data)
        self.patient.refresh_from_db()
        self.question.refresh_from_db()
        self.assertFalse(self.patient.is_active)
        self.assertFalse(self.question.consent)
        self.assertFalse(self.question.ai_assistance_consent)
        self.assertEqual(self.patient.purge_after.year, self.patient.deleted_at.year + 4)
        self.assertEqual(self.question.status, 'closed')
        self.assertTrue(Document.objects.filter(pk=self.document.pk).exists())
        self.client.force_authenticate(user=None)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + token)
        self.assertEqual(self.client.get('/api/v1/dossier/').status_code, 401)
        self.client.credentials()
        self.assertEqual(self.post('auth/refresh', {'refresh': str(refresh)}).status_code, 401)
        self.assertIn(self.post('auth/login', {'email': self.patient.email, 'password': self.password}).status_code, [401, 403])
        # Even accidental administrative activation cannot restore a closed account.
        self.patient.is_active = True
        self.patient.save(update_fields=['is_active'])
        self.assertIn(self.post('auth/login', {'email': self.patient.email, 'password': self.password}).status_code, [401, 403])
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get(f'/api/v1/questions/{self.question.pk}/context/').status_code, 404)

    def test_password_change_invalidates_all_sessions_and_validates_strength(self):
        refresh = RefreshToken.for_user(self.patient)
        token = str(refresh.access_token)
        for current, new in [('wrong', 'New-password-842!'), (self.password, self.password), (self.password, '123')]:
            self.assertEqual(self.post('auth/change-password', {'current_password': current, 'new_password': new}).status_code, 400)
        response = self.post('auth/change-password', {'current_password': self.password, 'new_password': 'New-password-842!'})
        self.assertEqual(response.status_code, 200, response.data)
        self.patient.refresh_from_db()
        self.assertTrue(self.patient.check_password('New-password-842!'))
        self.client.force_authenticate(user=None)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + token)
        self.assertEqual(self.client.get('/api/v1/auth/me/').status_code, 401)
        self.client.credentials()
        self.assertEqual(self.post('auth/refresh', {'refresh': str(refresh)}).status_code, 401)

    def test_export_is_private_contains_owned_files_and_excludes_drafts_secrets_and_others(self):
        response = self.client.get('/api/v1/auth/data-export/')
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response['Cache-Control'], 'no-store, private')
        self.assertEqual(base64.b64decode(response.data['document_files'][0]['content_base64']), b'%PDF-private')
        text = str(response.data)
        for secret in ['PRIVATE DRAFT', 'OTHER PATIENT SECRET', self.patient.password, self.password]:
            self.assertNotIn(secret, text)
        self.assertIn('Private Patient', text)
        self.client.force_authenticate(self.doctor)
        for path in ['auth/privacy', 'auth/data-export']:
            self.assertEqual(self.client.get('/api/v1/' + path + '/').status_code, 403)
        self.assertEqual(self.post('auth/delete-account', {'password': self.password, 'confirmation': 'SUPPRIMER'}).status_code, 403)

    def test_privacy_update_and_bulk_revocation_are_scoped_and_idempotent(self):
        other = Question.objects.create(patient=self.other, disease=self.disease, text='Other', consent=True)
        self.assertEqual(self.post('auth/privacy', {'accepted': True, 'version': 'old'}).status_code, 400)
        response = self.post('auth/privacy', {'accepted': True, 'version': PRIVACY_NOTICE_VERSION})
        self.assertEqual(response.status_code, 200)
        self.patient.refresh_from_db()
        accepted = self.patient.privacy_notice_accepted_at
        self.post('auth/privacy', {'accepted': True, 'version': PRIVACY_NOTICE_VERSION})
        self.patient.refresh_from_db()
        self.assertEqual(accepted, self.patient.privacy_notice_accepted_at)
        self.assertEqual(self.post('auth/revoke-sharing', {}).data['revoked'], 1)
        self.assertEqual(self.post('auth/revoke-sharing', {}).data['revoked'], 0)
        other.refresh_from_db()
        self.assertTrue(other.consent)

    def test_notifications_are_owned_persistent_and_marking_read_is_idempotent(self):
        url = '/api/v1/questions/notifications/'
        self.assertFalse(self.client.get(url).data['results'][0]['is_read'])
        self.assertEqual(self.post('questions/read-notifications', {'ids': [self.event.pk]}).status_code, 200)
        self.post('questions/read-notifications', {'ids': [self.event.pk]})
        self.assertEqual(NotificationReceipt.objects.count(), 1)
        self.assertTrue(self.client.get(url).data['results'][0]['is_read'])
        self.client.force_authenticate(self.other)
        self.assertEqual(self.post('questions/read-notifications', {'ids': [self.event.pk]}).status_code, 404)
        self.assertEqual(self.post('questions/read-notifications', {'ids': []}).status_code, 400)

    def test_retention_dry_run_due_date_and_retryable_physical_deletion(self):
        published = FAQEntry.objects.create(source=self.answer, disease=self.disease, question='Anonymous public question', answer='Anonymous public answer',
            language='fr', anonymized=True, prepared_by=self.doctor, published_by=self.doctor, published_at=timezone.now())
        file_name = self.document.file.name
        close_account(self.patient.pk, self.password, 'SUPPRIMER')
        self.patient.refresh_from_db()
        self.assertFalse(purge_account(self.patient.pk, now=self.patient.purge_after - timedelta(seconds=1)))
        User.objects.filter(pk=self.patient.pk).update(purge_after=timezone.now() - timedelta(seconds=1))
        output = StringIO()
        call_command('purge_expired_accounts', stdout=output)
        self.assertIn('Simulation', output.getvalue())
        self.assertTrue(Document.objects.filter(patient=self.patient).exists())
        self.assertTrue(purge_account(self.patient.pk))
        self.assertFalse(DossierCollection.objects.filter(patient=self.patient).exists())
        self.assertFalse(PatientProfile.objects.filter(user=self.patient).exists())
        self.assertFalse(Document.objects.filter(patient=self.patient).exists())
        self.question.refresh_from_db()
        self.assertEqual(self.question.shared_snapshot, {})
        self.assertEqual(self.question.text, '')
        self.answer.refresh_from_db()
        self.assertEqual(self.answer.text, '')
        published.refresh_from_db()
        self.assertEqual(published.answer, 'Anonymous public answer')
        self.patient.refresh_from_db()
        self.assertTrue(self.patient.email.endswith('@deleted.invalid'))
        self.assertEqual(self.patient.phone, '')
        self.assertFalse(self.patient.has_usable_password())
        self.assertIsNotNone(self.patient.purged_at)
        self.assertTrue(PendingFileDeletion.objects.filter(name=file_name).exists())
        with patch('accounts.lifecycle.default_storage.delete', side_effect=OSError('Storage unavailable')):
            with self.assertRaises(OSError):
                delete_pending_files()
        self.assertTrue(PendingFileDeletion.objects.filter(name=file_name).exists())
        self.assertEqual(delete_pending_files(), 1)
        self.assertFalse(self.document.file.storage.exists(file_name))
        self.assertFalse(purge_account(self.patient.pk))
        self.assertTrue(DossierCollection.objects.filter(patient=self.other).exists())

    def test_retention_preserves_leap_day_and_never_purges_active_accounts(self):
        stamp = datetime(2024, 2, 29, tzinfo=dt_timezone.utc)
        self.assertEqual(retention_deadline(stamp), datetime(2028, 2, 29, tzinfo=dt_timezone.utc))
        self.assertFalse(purge_account(self.patient.pk, now=timezone.now() + timedelta(days=2000)))
