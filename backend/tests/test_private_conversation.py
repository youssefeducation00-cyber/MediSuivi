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
