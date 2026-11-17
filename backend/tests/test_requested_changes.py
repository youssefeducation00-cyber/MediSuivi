from datetime import date
from rest_framework.test import APITestCase
from accounts.models import User
from medical.models import Disease, PatientProfile, PatientDisease, HealthHistory
from questions.models import Question, WorkflowEvent
from rest_framework_simplejwt.tokens import RefreshToken
import uuid


class RequestedChangesTests(APITestCase):
    def setUp(self):
        self.patient = User.objects.create_user('changes@example.test', 'Tests-only-password-123', email_verified=True)
        self.mod = User.objects.create_user('mod-changes@example.test', 'Tests-only-password-123', role='moderator', email_verified=True)
        self.doctor = User.objects.create_user('doctor-changes@example.test', 'Tests-only-password-123', role='specialist', email_verified=True, professional_verified=True)
        self.disease = Disease.objects.get(code='diabetes')
        PatientProfile.objects.create(user=self.patient, birth_date=date(1990, 1, 1), sex='Masculin')
        PatientDisease.objects.create(patient=self.patient, disease=self.disease)
        HealthHistory.objects.create(patient=self.patient, kind='allergy', label='Pollen')
        self.question = Question.objects.create(patient=self.patient, disease=self.disease, text='Question', consent=True)

    def test_suspension_requires_moderator_and_reason_and_preserves_history(self):
        token = str(RefreshToken.for_user(self.patient).access_token)
        url = f'/api/v1/questions/{self.question.pk}/suspend-patient/'
        for user in [self.patient, self.doctor]:
            self.client.force_authenticate(user)
            self.assertEqual(self.client.post(url, {'detail': 'Abus répétés'}).status_code, 403)
        self.client.force_authenticate(self.mod)
        self.assertEqual(self.client.post(url, {'detail': '   '}).status_code, 400)
        response = self.client.post(url, {'detail': 'Abus répétés'})
        self.assertEqual(response.status_code, 200, response.data)
        self.patient.refresh_from_db()
        self.assertFalse(self.patient.is_active)
        self.assertTrue(Question.objects.filter(pk=self.question.pk).exists())
        self.assertEqual(WorkflowEvent.objects.get(action='suspend_patient').detail, 'Abus répétés')
        self.client.post(url, {'detail': 'Encore'})
        self.assertEqual(WorkflowEvent.objects.filter(action='suspend_patient').count(), 1)
        self.client.force_authenticate(user=None)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + token)
        self.assertEqual(self.client.get('/api/v1/auth/me/').status_code, 401)

    def test_context_is_opt_in_immutable_and_only_for_assigned_specialist(self):
        self.client.force_authenticate(self.patient)
        payload = {'client_request_id': str(uuid.uuid4()), 'dossier_revision': 0, 'text': 'Question avec contexte',
                   'disease': 'diabetes', 'language': 'fr', 'consent': True}
        url = '/api/v1/questions/submit-from-dossier/'
        response = self.client.post(url, payload, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        self.assertNotIn('patient_context', Question.objects.get(pk=response.data['id']).shared_snapshot)
        payload.update(client_request_id=str(uuid.uuid4()), share_patient_context=True)
        response = self.client.post(url, payload, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        q = Question.objects.get(pk=response.data['id'])
        self.assertEqual(q.shared_snapshot['patient_context']['history'][0]['label'], 'Pollen')
        HealthHistory.objects.filter(patient=self.patient).update(label='Changed')
        q.specialist = self.doctor
        q.status = 'assigned'
        q.save()
        detail = f'/api/v1/questions/{q.pk}/context/'
        self.assertEqual(self.client.get(detail).status_code, 403)
        self.client.force_authenticate(self.mod)
        self.assertEqual(self.client.get(detail).status_code, 403)
        self.client.force_authenticate(self.doctor)
        response = self.client.get(detail)
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data['patient_context']['history'][0]['label'], 'Pollen')
        q.consent = False
        q.save()
        self.assertIn(self.client.get(detail).status_code, [403, 404])
