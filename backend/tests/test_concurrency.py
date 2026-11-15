from concurrent.futures import ThreadPoolExecutor
from unittest import skipUnless
from django.db import connection, connections
from django.test import TransactionTestCase
from rest_framework.exceptions import ValidationError
from accounts.models import User
from medical.models import Disease
from questions.models import Question, Answer, WorkflowEvent
from questions.services import validate_answer


@skipUnless(connection.vendor == 'postgresql', 'PostgreSQL row locking required')
class ConcurrentValidationTests(TransactionTestCase):
    def test_only_one_concurrent_dossier_save_succeeds(self):
        from rest_framework.test import APIClient
        from medical.models import PatientProfile
        patient = User.objects.create_user('dossier-parallel@example.test', 'Long-password-123', email_verified=True)

        def save(name):
            try:
                client = APIClient()
                client.force_authenticate(User.objects.get(pk=patient.pk))
                return client.patch('/api/v1/dossier/', {
                    'revision': 0, 'profile': {'full_name': name},
                }, format='json').status_code
            finally:
                connections.close_all()

        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(save, ['First device', 'Second device']))
        self.assertEqual(sorted(results), [200, 409])
        self.assertEqual(PatientProfile.objects.get(user=patient).dossier_revision, 1)

    def test_only_one_concurrent_refresh_rotation_succeeds(self):
        from accounts.services import tokens
        from accounts.views import ActiveRefreshSerializer
        from rest_framework_simplejwt.exceptions import TokenError
        patient = User.objects.create_user('refresh-patient@example.test', 'Long-password-123', email_verified=True)
        refresh = tokens(patient)['refresh']

        def rotate():
            try:
                ActiveRefreshSerializer().validate({'refresh': refresh})
                return True
            except TokenError:
                return False
            finally:
                connections.close_all()

        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(lambda _: rotate(), range(2)))
        self.assertEqual(sorted(results), [False, True])

    def test_only_one_concurrent_validation_succeeds(self):
        patient = User.objects.create_user('parallel-patient@example.test', 'Long-password-123', email_verified=True)
        doctor = User.objects.create_user('parallel-doctor@example.test', 'Long-password-123',
                                         role='specialist', email_verified=True, professional_verified=True)
        # TransactionTestCase flushes the DB: don't depend on migration seed ordering.
        disease = Disease.objects.create(code='parallel-diabetes', name_fr='Diabète', name_ar='السكري')
        question = Question.objects.create(patient=patient, disease=disease, text='Question', consent=True,
                                            specialist=doctor, revision=1, status='review')
        Answer.objects.create(question=question, specialist=doctor, revision=1, text='Exact', language='fr')

        def validate():
            try:
                actor = User.objects.get(pk=doctor.pk)
                validate_answer(question.pk, actor, 1, 'Exact')
                return True
            except ValidationError:
                return False
            finally:
                connections.close_all()

        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(lambda _: validate(), range(2)))
        self.assertEqual(sorted(results), [False, True])
        self.assertEqual(WorkflowEvent.objects.filter(question=question, action='validate').count(), 1)
