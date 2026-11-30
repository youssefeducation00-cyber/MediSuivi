from rest_framework.test import APITestCase
from accounts.models import User
from medical.models import PatientProfile, PatientDisease, HealthHistory


class DossierTests(APITestCase):
    url = '/api/v1/dossier/'

    def setUp(self):
        self.patient = User.objects.create_user('dossier@example.test', 'Test-password-453', email_verified=True)
        self.client.force_authenticate(self.patient)

    def save(self, values):
        return self.client.patch(self.url, values, format='json')

    def test_patient_dossier_responses_are_not_cacheable(self):
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 200)
        self.assertCountEqual(response['Cache-Control'].split(', '), ['no-store', 'private'])

    def test_collections_roundtrip_partial_updates_deletion_and_isolation(self):
        collections = {
            'treatments': [{'id': 't1', 'title': 'Traitement', 'details': {'dose': '1'}}],
            'reminders': [{'id': 'r1', 'treatmentId': 't1', 'time': '08:00'}],
            'documents': [{'text': 'Ordonnance', 'imageBase64': 'iVBORw0KGgo='}],
            'measures': [{'disease': 'Diabète', 'value': 1.1}],
            'questions': [{'text': 'Question de test'}],
            'requests': [{'id': 'q1', 'status': 'pending'}],
            'preferences': [{'language': 'ar', 'selection:/consent:Partage': True}],
        }
        response = self.save({'revision': 0, 'collections': collections})
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(self.client.get(self.url).data['collections'], collections)
        response = self.save({'revision': 1, 'collections': {'treatments': []}})
        self.assertEqual(response.status_code, 200, response.data)
        snapshot = self.client.get(self.url).data['collections']
        self.assertEqual(snapshot['treatments'], [])
        self.assertEqual(snapshot['documents'], collections['documents'])
        other = User.objects.create_user('other@example.test', 'Test-password-453', email_verified=True)
        self.client.force_authenticate(other)
        self.assertEqual(self.client.get(self.url).data['collections'], {})

    def test_invalid_or_conflicting_collections_do_not_overwrite_saved_records(self):
        self.assertEqual(self.save({'revision': 0, 'collections': {'reminders': [{'id': 'r1'}]}}).status_code, 200)
        self.assertEqual(self.save({'revision': 0, 'collections': {'reminders': []}}).status_code, 409)
        self.assertEqual(self.save({'revision': 1, 'collections': {'unknown': []}}).status_code, 400)
        self.assertEqual(self.save({'revision': 1, 'collections': {'reminders': ['invalid']}}).status_code, 400)
        self.assertEqual(self.client.get(self.url).data['collections']['reminders'], [{'id': 'r1'}])

    def test_roundtrip_profile_diseases_and_structured_history(self):
        self.assertEqual(self.client.get(self.url).data['revision'], 0)
        record = {'relationship': 'Mère', 'disease': 'Diabète', 'text': 'Mère : Diabète'}
        response = self.save({'revision': 0, 'profile': {'full_name': 'Test Patient', 'phone': '0612345678',
            'address': 'Adresse test', 'birth_date': '1990-02-03', 'height_cm': '172.50', 'weight_kg': '65.00',
            'onboarding_route': '/history-allergies', 'tracking_details': {'Diabète': {'Type': 'Type 2'}}},
            'diseases': ['diabetes', 'asthma'], 'history': [{'kind': 'history', 'label': 'Diabète',
            'note': record['text'], 'details': {'collection': 'record:Antécédents familiaux', 'record': record}}]})
        self.assertEqual(response.status_code, 200, response.data)
        snapshot = self.client.get(self.url).data
        self.assertEqual(snapshot['profile']['full_name'], 'Test Patient')
        self.assertEqual(snapshot['profile']['birth_date'], '1990-02-03')
        self.assertCountEqual(snapshot['diseases'], ['diabetes', 'asthma'])
        self.assertEqual(snapshot['history'][0]['details']['record'], record)
        self.assertEqual(snapshot['revision'], 1)

    def test_stale_or_retried_write_is_rejected_without_duplicates(self):
        values = {'revision': 0, 'history': [{'kind': 'allergy', 'label': 'Pollen'}]}
        self.assertEqual(self.save(values).status_code, 200)
        self.assertEqual(self.save(values).status_code, 409)
        self.assertEqual(HealthHistory.objects.filter(patient=self.patient).count(), 1)

    def test_stale_history_edit_returns_conflict_after_record_was_deleted(self):
        created = self.save({'revision': 0, 'history': [{'kind': 'allergy', 'label': 'Pollen'}]})
        record_id = created.data['history'][0]['id']
        self.assertEqual(self.save({'revision': 1, 'history': []}).status_code, 200)
        self.assertEqual(self.save({'revision': 1, 'history': [
            {'id': record_id, 'kind': 'allergy', 'label': 'Pollen corrigé'},
        ]}).status_code, 409)
        self.assertFalse(HealthHistory.objects.filter(pk=record_id).exists())

    def test_invalid_part_rolls_back_entire_dossier(self):
        response = self.save({'revision': 0, 'profile': {'full_name': 'Invalid change'},
                              'diseases': ['unknown'], 'history': [{'kind': 'allergy', 'label': 'Pollen'}]})
        self.assertEqual(response.status_code, 400)
        self.assertFalse(PatientProfile.objects.filter(user=self.patient, full_name='Invalid change').exists())
        self.assertFalse(HealthHistory.objects.filter(patient=self.patient).exists())
        self.assertEqual(self.client.get(self.url).data['revision'], 0)

    def test_accounts_and_roles_are_isolated(self):
        self.save({'revision': 0, 'profile': {'full_name': 'Private patient'}, 'diseases': ['diabetes']})
        other = User.objects.create_user('other-dossier@example.test', 'Test-password-453', email_verified=True)
        self.client.force_authenticate(other)
        self.assertEqual(self.client.get(self.url).data['diseases'], [])
        self.assertEqual(self.client.get(self.url).data['profile']['full_name'], '')
        doctor = User.objects.create_user('doctor-dossier@example.test', 'Test-password-453', role='specialist',
                                         email_verified=True, professional_verified=True)
        self.client.force_authenticate(doctor)
        self.assertEqual(self.client.get(self.url).status_code, 403)
        self.assertEqual(self.save({'revision': 1, 'profile': {'full_name': 'Unauthorized'}}).status_code, 403)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(self.url).status_code, 401)

    def test_disease_changes_retain_existing_association_details(self):
        self.save({'revision': 0, 'diseases': ['asthma', 'diabetes']})
        association = PatientDisease.objects.get(patient=self.patient, disease__code='asthma')
        association.subtype = 'Existing subtype'
        association.peak_flow_prescribed = True
        association.save()
        self.save({'revision': 1, 'diseases': ['diabetes']})
        self.save({'revision': 2, 'diseases': ['asthma', 'diabetes']})
        association.refresh_from_db()
        self.assertTrue(association.active)
        self.assertTrue(association.peak_flow_prescribed)
        self.assertEqual(association.subtype, 'Existing subtype')

    def test_invalid_profile_and_missing_revision_are_rejected(self):
        for profile in [{'birth_date': '2999-01-01'}, {'height_cm': '-1'}, {'onboarding_route': '/admin'},
                        {'tracking_details': []}]:
            self.assertEqual(self.save({'revision': 0, 'profile': profile}).status_code, 400)
        self.assertEqual(self.save({'profile': {'full_name': 'Missing revision'}}).status_code, 400)

    def test_height_and_weight_are_required_to_continue_onboarding(self):
        response = self.save({'revision': 0, 'profile': {'onboarding_route': '/history-allergies'}})
        self.assertEqual(response.status_code, 400)
        self.assertEqual(set(response.data['profile']), {'height_cm', 'weight_kg'})
        response = self.save({'revision': 0, 'profile': {
            'onboarding_route': '/history-allergies', 'height_cm': '170', 'weight_kg': '68',
        }})
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data['profile']['blood_group'], '')
        self.assertEqual(self.save({'revision': 1, 'profile': {'weight_kg': None}}).status_code, 400)

    def test_individual_endpoints_invalidate_stale_aggregate_writes(self):
        self.client.get(self.url)
        response = self.client.patch('/api/v1/profile/', {'full_name': 'Updated separately'}, format='json')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.save({'revision': 0, 'profile': {'full_name': 'Stale'}}).status_code, 409)
        response = self.client.post('/api/v1/health-history/', {'kind': 'allergy', 'label': 'Pollen'}, format='json')
        self.assertEqual(response.status_code, 201)
        self.assertEqual(self.client.get(self.url).data['revision'], 2)

    def test_history_ids_are_preserved_and_foreign_ids_are_rejected(self):
        response = self.save({'revision': 0, 'history': [{'kind': 'allergy', 'label': 'Pollen'}]})
        record_id = response.data['history'][0]['id']
        response = self.save({'revision': 1, 'history': [
            {'id': record_id, 'kind': 'allergy', 'label': 'Pollen corrigé'},
            {'kind': 'history', 'label': 'Séjour'},
        ]})
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data['history'][0]['id'], record_id)
        self.assertEqual(HealthHistory.objects.get(pk=record_id).label, 'Pollen corrigé')
        self.assertEqual(self.save({'revision': 2, 'history': [
            {'id': 999999, 'kind': 'allergy', 'label': 'Inaccessible'},
        ]}).status_code, 400)
        self.assertEqual(HealthHistory.objects.filter(patient=self.patient).count(), 2)
