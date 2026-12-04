import os
from unittest import skipUnless
from unittest.mock import patch
from django.utils import timezone
from rest_framework.test import APITestCase

from accounts.models import User
from medical.models import Disease
from questions.models import Answer, Question


class PrivateConversationTests(APITestCase):
    def setUp(self):
        self.patient = self.account('patient')
        self.other = self.account('other')
        self.doctor = self.account('doctor', 'specialist')
        self.other_doctor = self.account('other-doctor', 'specialist')
        self.moderator = self.account('moderator', 'moderator')
        self.question = Question.objects.create(
            patient=self.patient, specialist=self.doctor, consent=True,
            disease=Disease.objects.get(code='diabetes'), text='Question',
            status=Question.Status.REVIEW, revision=1,
        )
        self.url = f'/api/v1/questions/{self.question.pk}/private-messages/'

    def account(self, name, role='patient'):
        return User.objects.create_user(
            f'{name}@example.test', 'Test-password-123', role=role,
            email_verified=True, professional_verified=role == 'specialist',
        )

    def validate(self):
        Answer.objects.create(
            question=self.question, specialist=self.doctor, revision=1,
            text='Réponse validée', language='fr', validated_at=timezone.now(),
            validated_by=self.doctor,
        )
        self.question.status = Question.Status.ANSWERED
        self.question.save(update_fields=['status'])

    @patch('questions.views.translate_message', return_value='')
    def test_translation_with_changed_numeric_sign_is_never_served_from_cache(self, translate):
        self.validate()
        self.question.text = 'ما القيمة؟'
        self.question.save(update_fields=['text'])
        answer = self.question.answers.get()
        answer.text = 'Valeur : -2,5'
        answer.translations = {'ar': 'القيمة: +٢٫٥'}
        answer.save(update_fields=['text', 'translations'])
        self.client.force_authenticate(self.patient)
        path = f'/api/v1/questions/{self.question.pk}/message-translation/'
        response = self.client.post(path, {'revision': 1, 'language': 'ar'}, format='json')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['text'], '')
        translate.assert_called_once_with('Valeur : -2,5', 'ar')

        translate.return_value = 'القيمة: −٢٫٥'
        response = self.client.post(path, {'revision': 1, 'language': 'ar'}, format='json')
        self.assertEqual(response.data['text'], translate.return_value)
        answer.refresh_from_db()
        self.assertEqual(answer.translations['ar'], translate.return_value)

    def test_only_participants_can_read_and_send_after_validation(self):
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.client.post(self.url, {'text': 'Avant'}).status_code, 404)
        self.validate()
        response = self.client.post(self.url, {'text': 'Merci', 'sender_role': 'specialist'}, format='json')
        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data['sender_role'], 'patient')
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get(self.url).data['results'][0]['text'], 'Merci')
        self.assertEqual(self.client.post(self.url, {'text': 'Réponse privée'}).status_code, 201)
        for user, expected in [(self.moderator, 403), (self.other_doctor, 404), (self.other, 404)]:
            self.client.force_authenticate(user)
            self.assertEqual(self.client.get(self.url).status_code, expected)
            self.assertEqual(self.client.post(self.url, {'text': 'Refusé'}).status_code, expected)
        self.client.force_authenticate(self.moderator)
        detail = self.client.get(f'/api/v1/questions/{self.question.pk}/')
        self.assertNotContains(detail, 'Réponse privée')

    def test_closure_keeps_history_readable_and_revocation_blocks_it(self):
        self.validate()
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.client.post(self.url, {'text': 'Message'}).status_code, 201)
        self.question.status = Question.Status.CLOSED
        self.question.save(update_fields=['status'])
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.data['read_only'])
        self.assertEqual(self.client.post(self.url, {'text': 'Après'}).status_code, 403)
        self.question.revoked_at = timezone.now()
        self.question.consent = False
        self.question.save(update_fields=['revoked_at', 'consent'])
        for user in (self.patient, self.doctor):
            self.client.force_authenticate(user)
            self.assertEqual(self.client.get(self.url).status_code, 404)

    def test_one_step_answer_is_exact_and_stale_send_cannot_replace_it(self):
        self.question.status = 'assigned'
        self.question.save()
        self.client.force_authenticate(self.doctor)
        path = f'/api/v1/questions/{self.question.pk}/send-answer/'
        data = {'expected_revision': 1, 'text': 'مرحبا بكم'}
        sent = self.client.post(path, data, format='json')
        self.assertEqual(sent.status_code, 200, sent.data)
        self.assertEqual(sent.data['approved']['language'], 'ar')
        self.assertEqual(sent.data['approved']['text'], data['text'])
        self.assertEqual(self.client.post(path, data, format='json').status_code, 400)
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.client.post(path, data, format='json').status_code, 403)

    @patch('questions.views.translate_message', return_value='موعد')
    def test_translation_is_scoped_to_participants_and_cached_per_version(self, translate):
        self.question.text = 'متى موعدي؟'
        self.question.save(update_fields=['text'])
        self.validate()
        path = f'/api/v1/questions/{self.question.pk}/message-translation/'
        data = {'revision': 1, 'language': 'ar'}
        for outsider in [self.other, self.moderator, self.other_doctor]:
            self.client.force_authenticate(outsider)
            self.assertIn(self.client.post(path, data, format='json').status_code, [403, 404])
        translate.assert_not_called()
        self.client.force_authenticate(self.patient)
        for _ in range(2):
            self.assertEqual(self.client.post(path, data, format='json').data['text'], 'موعد')
        translate.assert_called_once()
        self.question.consent = False
        self.question.save()
        self.assertEqual(self.client.post(path, data, format='json').status_code, 404)

    @patch('questions.views.translate_message', return_value='Message traduit')
    def test_patient_message_translated_for_doctor_before_delivery(self, translate):
        self.validate()
        self.client.force_authenticate(self.patient)
        response = self.client.post(self.url, {'text': 'غدا'}, format='json')
        self.assertEqual(response.status_code, 201)
        translate.assert_called_once_with('غدا', 'fr')
        self.client.force_authenticate(self.doctor)
        path = f'/api/v1/questions/{self.question.pk}/message-translation/'
        self.assertEqual(self.client.post(path, {'message_id': response.data['id'], 'language': 'ar'},
                                         format='json').data['text'], 'Message traduit')
        translate.assert_called_once()

    @skipUnless(os.environ.get('RUN_LOCAL_TRANSLATION') == '1', 'Requires installed translation models')
    def test_local_models_round_trip_across_both_accounts(self):
        self.question.status = 'assigned'
        self.question.text = 'متى موعدي؟'
        self.question.save()
        base = f'/api/v1/questions/{self.question.pk}/'
        original = 'Bonjour, votre rendez-vous est jeudi.'
        self.client.force_authenticate(self.doctor)
        sent = self.client.post(base + 'send-answer/', {'expected_revision': 1, 'text': original}, format='json')
        self.assertEqual(sent.status_code, 200, sent.data)
        self.client.force_authenticate(self.patient)
        path = base + 'message-translation/'
        arabic = self.client.post(path, {'revision': sent.data['revision'], 'language': 'fr'}, format='json')
        self.assertEqual(arabic.data['language'], 'ar')
        self.assertIn('خميس', arabic.data['text'])
        self.assertEqual(self.client.get(self.url).data['answer']['text'], original)
        reply = 'شكرا، سأحضر يوم الخميس.'
        message = self.client.post(self.url, {'text': reply}, format='json')
        self.assertEqual(message.status_code, 201, message.data)
        self.client.force_authenticate(self.doctor)
        french = self.client.post(path, {'message_id': message.data['id'], 'language': 'ar'}, format='json')
        self.assertEqual(french.data['language'], 'fr')
        self.assertIn('jeudi', french.data['text'].lower())
        self.assertEqual(self.client.get(self.url).data['results'][0]['text'], reply)
