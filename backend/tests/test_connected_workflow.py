import base64
import copy
import uuid
from datetime import timedelta
from django.utils import timezone
from rest_framework.test import APITestCase
from accounts.models import User
from medical.models import Disease, DossierCollection, PatientProfile, PatientDisease
from questions.models import ModerationReceipt, Question
from unittest.mock import patch


class ConnectedWorkflowTests(APITestCase):
    def setUp(self):
        self.patient = User.objects.create_user('connected-patient@example.test', 'Tests-only-password-123', email_verified=True)
        self.other = User.objects.create_user('connected-other@example.test', 'Tests-only-password-123', email_verified=True)
        self.mod = User.objects.create_user('connected-mod@example.test', 'Tests-only-password-123', role='moderator', email_verified=True)
        self.doctor = User.objects.create_user('connected-doctor@example.test', 'Tests-only-password-123', role='specialist', email_verified=True, professional_verified=True)
        self.doctor2 = User.objects.create_user('connected-doctor2@example.test', 'Tests-only-password-123', role='specialist', email_verified=True, professional_verified=True)
        self.disease = Disease.objects.get(code='diabetes')
        self.profile = PatientProfile.objects.create(user=self.patient, dossier_revision=3)
        PatientDisease.objects.create(patient=self.patient, disease=self.disease)
        self.measures = [{'disease': 'Diabète', 'value': 1.1, 'unit': 'g/L',
            'date': (timezone.now() - timedelta(hours=1)).isoformat(), 'note': 'Selected only'},
            {'disease': 'Diabète', 'value': 2.2, 'unit': 'g/L',
             'date': (timezone.now() - timedelta(days=1)).isoformat(), 'note': 'Never shared'}]
        self.documents = [{'text': 'selected.pdf', 'fileBase64': base64.b64encode(b'%PDF-1.7\nfixture').decode(), 'size': 16},
                          {'text': 'unshared.pdf', 'fileBase64': base64.b64encode(b'%PDF-1.7\nprivate').decode()}]
        DossierCollection.objects.create(patient=self.patient, key='measures', records=self.measures)
        DossierCollection.objects.create(patient=self.patient, key='documents', records=self.documents)
        self.client.force_authenticate(self.patient)

    def payload(self, **changes):
        return {'client_request_id': str(uuid.uuid4()), 'dossier_revision': 3, 'disease': 'diabetes',
            'text': 'Question synthétique de test', 'language': 'fr', 'consent': True,
            'measurement_indices': [0], 'document_indices': [0], **changes}

    def post(self, path, data):
        return self.client.post('/api/v1/' + path + '/', data, format='json')

    def submit(self):
        response = self.post('questions/submit-from-dossier', self.payload())
        self.assertEqual(response.status_code, 201, response.data)
        return response.data['id']

    def assign(self, qid):
        self.client.force_authenticate(self.mod)
        response = self.post(f'questions/{qid}/moderate', {'operation': 'assign', 'specialist_id': self.doctor.pk})
        self.assertEqual(response.status_code, 200, response.data)
        self.client.force_authenticate(self.doctor)

    def test_unverified_specialist_loses_list_and_detail_access(self):
        qid = self.submit()
        self.assign(qid)
        self.doctor.professional_verified = False
        self.doctor.save(update_fields=['professional_verified'])
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/').status_code, 404)
        self.assertEqual(self.client.get('/api/v1/questions/').data['results'], [])

    def test_stale_draft_and_moderation_cannot_overwrite_a_new_revision(self):
        qid = self.submit()
        self.assign(qid)
        revision = Question.objects.get(pk=qid).revision
        saved = self.post(f'questions/{qid}/draft', {'text': 'Version récente', 'language': 'fr', 'expected_revision': revision})
        self.assertEqual(saved.status_code, 200)
        stale = self.post(f'questions/{qid}/draft', {'text': 'Version périmée', 'language': 'fr', 'expected_revision': revision})
        self.assertEqual(stale.status_code, 400)
        self.client.force_authenticate(self.mod)
        stale = self.post(f'questions/{qid}/moderate', {'operation': 'reject', 'detail': 'Ancienne vue', 'expected_revision': revision})
        self.assertEqual(stale.status_code, 400)
        self.assertEqual(Question.objects.get(pk=qid).status, 'review')

    def test_activity_projection_identifies_only_the_current_users_actions(self):
        qid = self.submit()
        self.assign(qid)
        self.client.force_authenticate(self.mod)
        events = self.client.get(f'/api/v1/questions/{qid}/').data['events']
        self.assertFalse(events[0]['is_mine'])
        self.assertTrue(events[-1]['is_mine'])

    def test_moderator_queue_only_returns_unconsulted_active_questions_per_moderator(self):
        question_id = self.submit()
        answered = Question.objects.create(
            patient=self.patient,
            disease=self.disease,
            text='Question déjà répondue',
            status='answered',
        )
        queue = '/api/v1/questions/?queue=unread'
        self.client.force_authenticate(self.mod)
        self.assertEqual(
            [row['id'] for row in self.client.get(queue).data['results']],
            [question_id],
        )
        self.client.get(f'/api/v1/questions/{question_id}/')
        self.assertEqual(self.client.get(queue).data['results'], [])

        other_moderator = User.objects.create_user(
            'connected-mod-2@example.test',
            'Tests-only-password-123',
            role='moderator',
            email_verified=True,
        )
        self.client.force_authenticate(other_moderator)
        self.assertEqual(
            [row['id'] for row in self.client.get(queue).data['results']],
            [question_id],
        )
        self.client.get(f'/api/v1/questions/{question_id}/')
        receipt = ModerationReceipt.objects.get(moderator=other_moderator, question_id=question_id)
        self.assertEqual(receipt.question_updated_at, Question.objects.get(pk=question_id).updated_at)
        self.assertNotIn(
            str(answered.pk),
            [row['id'] for row in self.client.get(queue).data['results']],
        )
        self.assertIn(
            str(answered.pk),
            [row['id'] for row in self.client.get('/api/v1/questions/').data['results']],
        )

    def test_real_role_circuit_minimizes_attachments_and_invalidates_approval(self):
        qid = self.submit()
        self.client.force_authenticate(self.mod)
        projection = self.client.get(f'/api/v1/questions/{qid}/').data
        for forbidden in ['shared_snapshot', 'draft', 'measurements', 'documents', 'patient']:
            self.assertNotIn(forbidden, projection)
        self.assertIsNone(projection['approved'])
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').status_code, 403)
        self.assign(qid)
        context = self.client.get(f'/api/v1/questions/{qid}/context/').data
        self.assertEqual(context['dossier_measurements'], [self.measures[0]])
        self.assertEqual(len(context['dossier_documents']), 1)
        self.assertNotIn('fileBase64', str(context['dossier_documents']))
        # Editing the current patient dossier never changes an existing share.
        DossierCollection.objects.filter(patient=self.patient, key='measures').update(records=[])
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').data['dossier_measurements'], [self.measures[0]])
        downloaded = self.client.get(f'/api/v1/questions/{qid}/snapshot-documents/0/')
        self.assertEqual(downloaded.status_code, 200)
        self.assertEqual(b''.join(downloaded.streaming_content), b'%PDF-1.7\nfixture')
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/snapshot-documents/1/').status_code, 404)
        draft = self.post(f'questions/{qid}/draft', {'text': 'Texte fictif relu', 'language': 'fr'})
        revision = draft.data['revision']
        self.client.force_authenticate(self.patient)
        self.assertIsNone(self.client.get(f'/api/v1/questions/{qid}/').data['approved'])
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.post(f'questions/{qid}/validate', {'revision': revision, 'text': 'Autre texte'}).status_code, 400)
        self.assertEqual(self.post(f'questions/{qid}/validate', {'revision': revision, 'text': 'Texte fictif relu'}).status_code, 200)
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/').data['approved']['text'], 'Texte fictif relu')
        self.assertIsNone(self.client.get(f'/api/v1/questions/{qid}/?language=ar').data['approved'])
        self.client.force_authenticate(self.doctor)
        self.post(f'questions/{qid}/draft', {'text': 'نسخة اختبار', 'language': 'ar'})
        self.client.force_authenticate(self.patient)
        self.assertIsNone(self.client.get(f'/api/v1/questions/{qid}/').data['approved'])
        self.assertEqual(self.post(f'questions/{qid}/revoke', {}).status_code, 200)
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').status_code, 404)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/snapshot-documents/0/').status_code, 404)

    def test_idempotency_replay_is_safe_and_changed_payload_conflicts(self):
        payload = self.payload()
        first = self.post('questions/submit-from-dossier', payload)
        second = self.post('questions/submit-from-dossier', payload)
        self.assertEqual(first.status_code, 201, first.data)
        self.assertEqual(first.data['id'], second.data['id'])
        self.assertEqual(Question.objects.count(), 1)
        self.assertEqual(Question.objects.first().events.count(), 1)
        response = self.post('questions/submit-from-dossier', {**payload, 'text': 'Changed'})
        self.assertEqual(response.status_code, 409)

    def test_stale_selection_and_invalid_indices_never_create_a_question(self):
        for changes, code in [({'dossier_revision': 2}, 409), ({'measurement_indices': [9]}, 409),
            ({'measurement_indices': [0, 0]}, 400), ({'document_indices': [-1]}, 400), ({'consent': False}, 400)]:
            with self.subTest(changes=changes):
                self.assertEqual(self.post('questions/submit-from-dossier', self.payload(**changes)).status_code, code)
                self.assertEqual(Question.objects.count(), 0)

    def test_invalid_units_counters_dates_and_cross_disease_records_are_rejected(self):
        for patch in [{'unit': 'unknown'}, {'value': -1}, {'value': float('inf')}, {'date': 'not-a-date'},
                      {'date': (timezone.now() + timedelta(days=1)).isoformat()}, {'disease': 'Asthme'}]:
            rows = copy.deepcopy(self.measures)
            rows[0].update(patch)
            # JSON serialization rejects Infinity, so use its string representation.
            if patch.get('value') == float('inf'):
                rows[0]['value'] = 'Infinity'
            DossierCollection.objects.filter(patient=self.patient, key='measures').update(records=rows)
            response = self.post('questions/submit-from-dossier', self.payload())
            self.assertEqual(response.status_code, 400, response.data)
        self.assertEqual(Question.objects.count(), 0)

    def test_reference_only_or_invalid_documents_cannot_be_shared(self):
        for row in [{'text': 'old.pdf', 'path': 'C:/private.pdf'}, {'text': 'fake.pdf', 'fileBase64': 'invalid'},
                    {'text': 'fake.pdf', 'fileBase64': base64.b64encode(b'not PDF').decode()}]:
            DossierCollection.objects.filter(patient=self.patient, key='documents').update(records=[row])
            response = self.post('questions/submit-from-dossier', self.payload())
            self.assertEqual(response.status_code, 400, response.data)
        self.assertEqual(Question.objects.count(), 0)

    def test_other_accounts_cannot_access_context_or_submit_patient_selections(self):
        qid = self.submit()
        for actor in [self.other, self.doctor2]:
            self.client.force_authenticate(actor)
            self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/').status_code, 404)
        for actor in [self.mod, self.doctor]:
            self.client.force_authenticate(actor)
            self.assertEqual(self.post('questions/submit-from-dossier', self.payload()).status_code, 403)

    def test_reassignment_and_category_change_cannot_bypass_snapshot_authorization(self):
        qid = self.submit()
        self.assign(qid)
        self.client.force_authenticate(self.mod)
        other_disease = Disease.objects.get(code='asthma')
        self.assertEqual(self.post(f'questions/{qid}/moderate', {'operation': 'categorize', 'disease_id': other_disease.pk}).status_code, 400)
        self.post(f'questions/{qid}/moderate', {'operation': 'assign', 'specialist_id': self.doctor2.pk})
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').status_code, 404)
        self.client.force_authenticate(self.doctor2)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').status_code, 200)

    def test_notifications_are_private_and_do_not_expose_drafts(self):
        qid = self.submit()
        self.assign(qid)
        self.post(f'questions/{qid}/draft', {'text': 'SECRET DRAFT', 'language': 'fr'})
        self.client.force_authenticate(self.patient)
        response = self.client.get('/api/v1/questions/notifications/')
        self.assertEqual(len(response.data['results']), 2)
        self.assertNotIn('SECRET DRAFT', str(response.data))
        self.client.force_authenticate(self.other)
        self.assertEqual(self.client.get('/api/v1/questions/notifications/').data['results'], [])

    def test_faq_synonyms_require_exact_medical_validation_and_search_in_both_languages(self):
        qid = self.submit()
        self.assign(qid)
        draft = self.post(f'questions/{qid}/draft', {'text': 'Texte de test', 'language': 'fr'})
        self.post(f'questions/{qid}/validate', {'revision': draft.data['revision'], 'text': 'Texte de test'})
        self.client.force_authenticate(self.mod)
        source = self.client.get(f'/api/v1/questions/{qid}/faq-source/').data['source']
        data = {'source': source, 'disease': self.disease.pk, 'question': 'Contenu synthétique',
            'answer': 'Information générale fictive.', 'language': 'fr', 'anonymized': True,
            'synonyms': ['contrôle', 'مُتَابَعَة', 'Œdème', 'Æther', 'ٱختبار']}
        proposal = self.post('faq-proposals', data)
        self.assertEqual(proposal.status_code, 201, proposal.data)
        publish = {k: proposal.data[k] for k in ['question', 'answer', 'language', 'revision', 'synonyms']}
        publish['anonymized'] = True
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.post(f"faq-proposals/{proposal.data['id']}/publish", {**publish, 'synonyms': ['changed']}).status_code, 400)
        self.assertEqual(self.post(f"faq-proposals/{proposal.data['id']}/publish", publish).status_code, 200)
        self.assertEqual(self.client.get('/api/v1/faq-proposals/').data['results'], [])
        for query in ['controle', 'متابعة', 'oedeme', 'aether', 'اختبار']:
            results = self.client.get('/api/v1/faq/', {'search': query, 'language': 'fr'}).data['results']
            self.assertEqual(len(results), 1)
        self.assertEqual(self.client.get('/api/v1/faq/', {'search': 'controle', 'language': 'ar'}).data['results'], [])

    def test_ai_translation_requires_separate_consent_and_never_validates_itself(self):
        qid = self.submit()
        self.assign(qid)
        with patch('questions.ai_assistance.translate', return_value='ترجمة اختبارية') as provider:
            response = self.post(f'questions/{qid}/translate', {'text': 'Texte synthétique', 'language': 'ar', 'anonymized': True})
            self.assertEqual(response.status_code, 403)
            provider.assert_not_called()
            Question.objects.filter(pk=qid).update(ai_assistance_consent=True)
            response = self.post(f'questions/{qid}/translate', {'text': 'Texte synthétique', 'language': 'ar', 'anonymized': True})
            self.assertEqual(response.status_code, 200, response.data)
            self.assertTrue(response.data['requires_validation'])
            self.assertEqual(Question.objects.get(pk=qid).answers.count(), 0)
            self.client.force_authenticate(self.patient)
            self.assertIsNone(self.client.get(f'/api/v1/questions/{qid}/').data['approved'])
            self.assertEqual(self.post(f'questions/{qid}/translate', {'text': 'Texte', 'language': 'ar', 'anonymized': True}).status_code, 403)

    def test_ai_unavailable_or_revoked_mid_request_does_not_prevent_direct_reply(self):
        from questions.ai_assistance import AIUnavailable
        qid = self.submit()
        self.assign(qid)
        Question.objects.filter(pk=qid).update(ai_assistance_consent=True)
        with patch('questions.ai_assistance.translate', side_effect=AIUnavailable()):
            self.assertEqual(self.post(f'questions/{qid}/translate', {'text': 'Texte', 'language': 'ar', 'anonymized': True}).status_code, 503)
        response = self.post(f'questions/{qid}/draft', {'text': 'Réponse directe', 'language': 'fr'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.post(f'questions/{qid}/validate', {'revision': response.data['revision'], 'text': 'Réponse directe'}).status_code, 200)
        def revoke_while_translating(*args):
            Question.objects.filter(pk=qid).update(consent=False)
            return 'Must never be returned'
        with patch('questions.ai_assistance.translate', side_effect=revoke_while_translating):
            response = self.post(f'questions/{qid}/translate', {'text': 'Texte', 'language': 'ar', 'anonymized': True})
            self.assertEqual(response.status_code, 403)
            self.assertNotIn('Must never be returned', str(response.data))
