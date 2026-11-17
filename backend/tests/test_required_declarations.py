from django.core.cache import cache
from rest_framework.test import APITestCase
from accounts.models import User
from medical.models import Disease, PatientDisease, HealthHistory


class RequiredDeclarationsTests(APITestCase):
    def setUp(self):
        cache.clear()
        self.patient = User.objects.create_user('declarations@example.test', 'Tests-only-password-123', email_verified=True)

    def test_registration_requires_email_password_and_professional_fields(self):
        self.client.force_authenticate(user=None)
        for endpoint in ['register', 'professional-register']:
            response = self.client.post('/api/v1/auth/' + endpoint + '/', {}, format='json')
            self.assertEqual(response.status_code, 400)
            self.assertIn('email', response.data)
            self.assertIn('password', response.data)
            if endpoint == 'professional-register':
                self.assertIn('specialty', response.data)
                self.assertIn('professional_number', response.data)

    def test_patient_privacy_agreement_is_required_versioned_and_server_timestamped(self):
        from accounts.serializers import PRIVACY_NOTICE_VERSION
        self.client.force_authenticate(user=None)
        payload = {'email': 'privacy@example.test', 'password': 'Unique-password-952!'}
        url = '/api/v1/auth/register/'
        for accepted, version in [(None, None), (False, PRIVACY_NOTICE_VERSION), (True, 'old-version')]:
            data = {**payload}
            if accepted is not None:
                data.update(privacy_notice_accepted=accepted, privacy_notice_version=version)
            response = self.client.post(url, data, format='json')
            self.assertEqual(response.status_code, 400, response.data)
            self.assertFalse(User.objects.filter(email=payload['email']).exists())
        response = self.client.post(url, {**payload, 'privacy_notice_accepted': True,
            'privacy_notice_version': PRIVACY_NOTICE_VERSION, 'privacy_notice_accepted_at': '2000-01-01T00:00:00Z'}, format='json')
        self.assertEqual(response.status_code, 201, response.data)
        user = User.objects.get(email=payload['email'])
        self.assertEqual(user.privacy_notice_version, PRIVACY_NOTICE_VERSION)
        self.assertIsNotNone(user.privacy_notice_accepted_at)
        self.assertGreater(user.privacy_notice_accepted_at.year, 2000)

    def save(self, payload):
        self.client.force_authenticate(self.patient)
        return self.client.patch('/api/v1/dossier/', payload, format='json')

    def test_empty_disease_list_requires_explicit_saved_declaration(self):
        self.assertEqual(self.save({'revision': 0, 'diseases': []}).status_code, 400)
        response = self.save({'revision': 0, 'diseases': [], 'collections': {'preferences': [{'noKnownDiseases': True}]}})
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data['diseases'], [])
        self.assertTrue(response.data['collections']['preferences'][0]['noKnownDiseases'])
        self.assertEqual(self.save({'revision': 1, 'diseases': ['asthma']}).status_code, 400)
        response = self.save({'revision': 1, 'diseases': ['asthma'], 'collections': {'preferences': [{'noKnownDiseases': False}]}})
        self.assertEqual(response.status_code, 200, response.data)

    def test_history_and_treatment_absence_cannot_contradict_records(self):
        for flag, collection in [
            ('noKnownAllergies', 'record:Allergies'), ('noMedicalHistory', 'record:Antécédents médicaux'),
            ('noFamilyHistory', 'record:Antécédents familiaux'), ('noSurgicalHistory', 'record:Chirurgies / hospitalisations'),
            ('noOtherDiseases', 'record:Autres maladies')]:
            response = self.save({'revision': 0, 'history': [{'kind': 'history', 'label': 'Test', 'details': {'collection': collection}}],
                                  'collections': {'preferences': [{flag: True}]}})
            self.assertEqual(response.status_code, 400, (flag, response.data))
        self.assertFalse(HealthHistory.objects.filter(patient=self.patient).exists())
        response = self.save({'revision': 0, 'collections': {'preferences': [{'noCurrentTreatments': True}], 'treatments': [{'text': 'Traitement'}]}})
        self.assertEqual(response.status_code, 400, response.data)
        response = self.save({'revision': 0, 'collections': {'preferences': [{'noKnownAllergies': True, 'noMedicalHistory': True,
            'noFamilyHistory': True, 'noSurgicalHistory': True, 'noOtherDiseases': True, 'noCurrentTreatments': True}]}})
        self.assertEqual(response.status_code, 200, response.data)
        response = self.client.get('/api/v1/dossier/')
        self.assertTrue(response.data['collections']['preferences'][0]['noFamilyHistory'])
