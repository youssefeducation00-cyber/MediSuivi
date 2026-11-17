import re
import tempfile
from datetime import timedelta
from django.core import mail
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.utils import timezone
from rest_framework.test import APITestCase
from accounts.models import User, LoginChallenge
from accounts.services import tokens
from medical.models import Disease, Indicator, PatientDisease, Measurement, MeasurementValue
from questions.models import Question, Answer


class BackendTests(APITestCase):
    def setUp(self):
        from django.core.cache import cache
        cache.clear()
        self.patient = User.objects.create_user('patient@example.test', 'A-long-pass-124', email_verified=True)
        self.other = User.objects.create_user('other@example.test', 'A-long-pass-124', email_verified=True)
        self.doctor = User.objects.create_user('doctor@example.test', 'A-long-pass-124', role='specialist',
                                                professional_verified=True, email_verified=True)
        self.doctor2 = User.objects.create_user('doctor2@example.test', 'A-long-pass-124', role='specialist',
                                                 professional_verified=True, email_verified=True)
        self.moderator = User.objects.create_user('moderator@example.test', 'A-long-pass-124', role='moderator', email_verified=True)
        self.disease = Disease.objects.get(code='diabetes')
        self.indicator = Indicator.objects.get(code='glucose')
        PatientDisease.objects.create(patient=self.patient, disease=self.disease)
        PatientDisease.objects.create(patient=self.other, disease=self.disease)
        self.client.force_authenticate(self.patient)

    def post(self, url, data=None):
        return self.client.post('/api/v1/' + url, data or {}, format='json')

    def question(self):
        response = self.post('questions/', {'text': 'Une question', 'disease': self.disease.pk, 'consent': True})
        self.assertEqual(response.status_code, 201, response.data)
        return response.data['id']

    def assign(self, qid, doctor=None):
        self.client.force_authenticate(self.moderator)
        response = self.post(f'questions/{qid}/moderate/', {'operation': 'assign', 'specialist_id': (doctor or self.doctor).pk})
        self.assertEqual(response.status_code, 200, response.data)
        self.client.force_authenticate(doctor or self.doctor)

    def validated(self):
        qid = self.question()
        self.assign(qid)
        response = self.post(f'questions/{qid}/draft/', {'text': 'Réponse relue', 'language': 'fr'})
        self.assertEqual(response.status_code, 200, response.data)
        revision = response.data['revision']
        response = self.post(f'questions/{qid}/validate/', {'revision': revision, 'text': 'Réponse relue'})
        self.assertEqual(response.status_code, 200, response.data)
        return qid

    def test_signup_cannot_choose_role_and_password_hashed(self):
        self.client.force_authenticate(None)
        response = self.post('auth/register/', {'privacy_notice_accepted': True, 'privacy_notice_version': '09-08-2026-11-17-v2', 'email': 'new@example.test', 'password': 'Strong-new-password-943', 'role': 'moderator'})
        self.assertEqual(response.status_code, 201, response.data)
        user = User.objects.get(email='new@example.test')
        self.assertEqual(user.role, 'patient')
        self.assertFalse(user.is_active)
        self.assertTrue(user.check_password('Strong-new-password-943'))
        code = re.search(r'\d{6}', mail.outbox[-1].body).group()
        challenge = response.data['challenge_id']
        response = self.post('auth/verify/', {'challenge_id': challenge, 'code': code})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.post('auth/verify/', {'challenge_id': challenge, 'code': code}).status_code, 400)
        self.assertEqual(self.post('auth/login/', {'email': user.email, 'password': 'Strong-new-password-943'}).status_code, 200)

    def test_duplicate_email_case_insensitive(self):
        self.client.force_authenticate(None)
        self.assertEqual(self.post('auth/register/', {'privacy_notice_accepted': True, 'privacy_notice_version': '09-08-2026-11-17-v2', 'email': 'PATIENT@example.test', 'password': 'Strong-new-password-943'}).status_code, 400)

    def test_weak_password_rejected(self):
        self.client.force_authenticate(None)
        self.assertEqual(self.post('auth/register/', {'privacy_notice_accepted': True, 'privacy_notice_version': '09-08-2026-11-17-v2', 'email': 'weak@example.test', 'password': '123'}).status_code, 400)

    def test_moderator_login_second_factor_and_refresh(self):
        self.client.force_authenticate(None)
        response = self.post('auth/login/', {'email': self.moderator.email, 'password': 'A-long-pass-124'})
        self.assertNotIn('access', response.data)
        code = re.search(r'\d{6}', mail.outbox[-1].body).group()
        challenge = response.data['challenge_id']
        response = self.post('auth/mfa/verify/', {'challenge_id': challenge, 'code': code})
        self.assertEqual(response.status_code, 200, response.data)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + response.data['access'])
        self.assertEqual(self.client.get('/api/v1/auth/me/').status_code, 200)
        self.assertEqual(self.post('auth/refresh/', {'refresh': response.data['refresh']}).status_code, 200)
        self.assertEqual(self.post('auth/mfa/verify/', {'challenge_id': challenge, 'code': code}).status_code, 400)

    def test_code_attempts_persist_and_expire(self):
        self.client.force_authenticate(None)
        response = self.post('auth/login/', {'email': self.moderator.email, 'password': 'A-long-pass-124'})
        challenge = response.data['challenge_id']
        real = re.search(r'\d{6}', mail.outbox[-1].body).group()
        wrong = '111111' if real != '111111' else '222222'
        for _ in range(5):
            self.assertEqual(self.post('auth/mfa/verify/', {'challenge_id': challenge, 'code': wrong}).status_code, 400)
        self.assertTrue(LoginChallenge.objects.get(pk=challenge).consumed)
        self.assertEqual(self.post('auth/mfa/verify/', {'challenge_id': challenge, 'code': real}).status_code, 400)

    def test_jwt_revoked_after_account_disabled(self):
        jwt = tokens(self.patient)
        self.patient.is_active = False
        self.patient.save()
        self.client.force_authenticate(None)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + jwt['access'])
        self.assertEqual(self.client.get('/api/v1/auth/me/').status_code, 401)
        self.assertEqual(self.post('auth/refresh/', {'refresh': jwt['refresh']}).status_code, 401)

    def test_logout_blacklists_refresh(self):
        jwt = tokens(self.patient)
        self.assertEqual(self.post('auth/logout/', {'refresh': jwt['refresh']}).status_code, 204)
        self.client.force_authenticate(None)
        self.assertEqual(self.post('auth/refresh/', {'refresh': jwt['refresh']}).status_code, 401)

    def test_profile_cannot_elevate_role(self):
        response = self.client.patch('/api/v1/auth/me/', {'role': 'moderator', 'professional_verified': True}, format='json')
        self.assertEqual(response.status_code, 200)
        self.patient.refresh_from_db()
        self.assertEqual(self.patient.role, 'patient')
        self.assertFalse(self.patient.professional_verified)

    def test_patient_isolation(self):
        qid = self.question()
        self.client.force_authenticate(self.other)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/').status_code, 404)
        self.assertEqual(self.client.get('/api/v1/questions/').data['count'], 0)
        self.assertEqual(self.post(f'questions/{qid}/revoke/').status_code, 404)

    def test_consent_required(self):
        response = self.post('questions/', {'text': 'Question', 'disease': self.disease.pk, 'consent': False})
        self.assertEqual(response.status_code, 400)

    def test_foreign_measurement_attachment_rejected(self):
        measure = Measurement.objects.create(patient=self.other, disease=self.disease, measured_at=timezone.now())
        response = self.post('questions/', {'text': 'Question', 'disease': self.disease.pk, 'consent': True, 'measurements': [str(measure.pk)]})
        self.assertEqual(response.status_code, 400)

    def test_draft_hidden_and_exact_validation(self):
        qid = self.question()
        self.assign(qid)
        response = self.post(f'questions/{qid}/draft/', {'text': 'Texte privé', 'language': 'fr'})
        revision = response.data['revision']
        self.assertEqual(self.post(f'questions/{qid}/validate/', {'revision': revision, 'text': 'Autre texte'}).status_code, 400)
        self.client.force_authenticate(self.patient)
        response = self.client.get(f'/api/v1/questions/{qid}/')
        self.assertNotIn('Texte privé', str(response.data))
        self.assertIsNone(response.data['approved'])
        self.client.force_authenticate(self.moderator)
        self.assertNotIn('Texte privé', str(self.client.get(f'/api/v1/questions/{qid}/').data))
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').status_code, 403)

    def test_answer_revision_invalidates_previous_validation(self):
        qid = self.validated()
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/').data['approved']['text'], 'Réponse relue')
        self.client.force_authenticate(self.doctor)
        self.post(f'questions/{qid}/draft/', {'text': 'نسخة جديدة', 'language': 'ar'})
        self.client.force_authenticate(self.patient)
        self.assertIsNone(self.client.get(f'/api/v1/questions/{qid}/').data['approved'])

    def test_reassignment_prevents_old_doctor_and_draft(self):
        qid = self.question()
        self.assign(qid)
        self.post(f'questions/{qid}/draft/', {'text': 'Ancien brouillon', 'language': 'fr'})
        self.assign(qid, self.doctor2)
        self.assertIsNone(self.client.get(f'/api/v1/questions/{qid}/context/').data['draft'])
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').status_code, 404)

    def test_revocation_hides_answer_and_denies_context(self):
        qid = self.validated()
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.post(f'questions/{qid}/revoke/').status_code, 200)
        self.assertIsNone(self.client.get(f'/api/v1/questions/{qid}/').data['approved'])
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get(f'/api/v1/questions/{qid}/context/').status_code, 404)

    def test_clarification_rejection_and_terminal_state(self):
        qid = self.question()
        self.client.force_authenticate(self.moderator)
        self.assertEqual(self.post(f'questions/{qid}/moderate/', {'operation': 'clarify', 'detail': ''}).status_code, 400)
        self.assertEqual(self.post(f'questions/{qid}/moderate/', {'operation': 'clarify', 'detail': 'Quand ?'}).status_code, 200)
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.post(f'questions/{qid}/clarify/', {'text': 'Hier'}).status_code, 200)
        self.client.force_authenticate(self.moderator)
        self.assertEqual(self.post(f'questions/{qid}/moderate/', {'operation': 'reject', 'detail': 'Hors périmètre'}).status_code, 200)
        self.assertEqual(self.post(f'questions/{qid}/moderate/', {'operation': 'assign', 'specialist_id': self.doctor.pk}).status_code, 400)

    def test_closed_question_cannot_change(self):
        qid = self.validated()
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.post(f'questions/{qid}/close/').status_code, 200)
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.post(f'questions/{qid}/draft/', {'text': 'Change', 'language': 'fr'}).status_code, 400)

    def test_unverified_specialist_cannot_be_assigned(self):
        qid = self.question()
        self.doctor.professional_verified = False
        self.doctor.save()
        self.client.force_authenticate(self.moderator)
        self.assertEqual(self.post(f'questions/{qid}/moderate/', {'operation': 'assign', 'specialist_id': self.doctor.pk}).status_code, 400)

    def test_measurement_validation_and_history(self):
        payload = {'disease': self.disease.pk, 'measured_at': timezone.now().isoformat(),
                   'values': [{'indicator': self.indicator.pk, 'value': '1.08', 'unit': 'g/L'}]}
        response = self.post('measurements/', payload)
        self.assertEqual(response.status_code, 201, response.data)
        mid = response.data['id']
        self.client.force_authenticate(self.other)
        self.assertEqual(self.client.get(f'/api/v1/measurements/{mid}/').status_code, 404)
        self.client.force_authenticate(self.patient)
        payload['values'][0]['unit'] = 'wrong'
        self.assertEqual(self.post('measurements/', payload).status_code, 400)
        payload['values'][0]['unit'] = 'g/L'
        payload['values'][0]['value'] = '-1'
        self.assertEqual(self.post('measurements/', payload).status_code, 400)
        payload['values'][0]['value'] = '1'
        payload['measured_at'] = (timezone.now() + timedelta(days=1)).isoformat()
        self.assertEqual(self.post('measurements/', payload).status_code, 400)
        self.assertEqual(self.client.get('/api/v1/measurements/?from=invalid').status_code, 400)

    def test_asthma_counts_and_prescription(self):
        asthma = Disease.objects.get(code='asthma')
        PatientDisease.objects.create(patient=self.patient, disease=asthma)
        values = [{'indicator': Indicator.objects.get(code=code).pk, 'value': '0', 'unit': 'nombre'} for code in ['attacks', 'treatment-intakes']]
        payload = {'disease': asthma.pk, 'measured_at': timezone.now().isoformat(), 'values': values}
        self.assertEqual(self.post('measurements/', payload).status_code, 201)
        payload['values'][0]['value'] = '0.5'
        self.assertEqual(self.post('measurements/', payload).status_code, 400)
        payload['values'][0]['value'] = '0'
        payload['values'].append({'indicator': Indicator.objects.get(code='peak-flow').pk, 'value': '300', 'unit': 'L/min'})
        self.assertEqual(self.post('measurements/', payload).status_code, 400)

    def test_reminder_foreign_treatment_and_weekdays(self):
        self.client.force_authenticate(self.other)
        tid = self.post('treatments/', {'name': 'Déclaré', 'dosage': 'Déjà prescrit'}).data['id']
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.post('reminders/', {'label': 'Rappel', 'time': '08:00', 'weekdays': [0], 'treatment': tid}).status_code, 400)
        self.assertEqual(self.post('reminders/', {'label': 'Rappel', 'time': '08:00', 'weekdays': [7]}).status_code, 400)
        self.assertEqual(self.post('reminders/', {'label': 'Rappel', 'time': '08:00', 'weekdays': [0, 1]}).status_code, 201)

    def test_faq_separate_validation_and_no_private_source(self):
        qid = self.validated()
        answer = Answer.objects.get(question_id=qid, validated_at__isnull=False)
        self.client.force_authenticate(self.moderator)
        response = self.post('faq-proposals/', {'source': answer.pk, 'disease': self.disease.pk,
            'question': 'Question générale', 'answer': 'Réponse générale', 'language': 'fr', 'anonymized': True})
        self.assertEqual(response.status_code, 201, response.data)
        fid = response.data['id']
        self.assertEqual(self.client.get('/api/v1/faq/').data['count'], 0)
        payload = {'revision': 1, 'question': 'Question générale', 'answer': 'Réponse générale', 'language': 'fr', 'anonymized': True}
        self.assertEqual(self.post(f'faq-proposals/{fid}/publish/', payload).status_code, 403)
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.post(f'faq-proposals/{fid}/publish/', payload).status_code, 200)
        self.client.force_authenticate(self.patient)
        row = self.client.get('/api/v1/faq/').data['results'][0]
        self.assertNotIn('source', row)
        self.assertNotIn('prepared_by', row)
        self.assertEqual(self.client.get('/api/v1/faq/?language=ar').data['count'], 0)

    def test_faq_identifiers_rejected(self):
        qid = self.validated()
        answer = Answer.objects.get(question_id=qid, validated_at__isnull=False)
        self.client.force_authenticate(self.moderator)
        self.assertEqual(self.post('faq-proposals/', {'source': answer.pk, 'disease': self.disease.pk,
            'question': 'Adresse patient@example.test', 'answer': 'Réponse', 'language': 'fr', 'anonymized': True}).status_code, 400)

    def test_moderator_can_revise_faq_but_patients_only_see_revalidated_text(self):
        qid = self.validated()
        answer = Answer.objects.get(question_id=qid, validated_at__isnull=False)
        self.client.force_authenticate(self.moderator)
        content = {'question': 'Question générale', 'answer': 'Réponse générale', 'language': 'fr', 'anonymized': True, 'synonyms': []}
        created = self.post('faq-proposals/', {'source': answer.pk, 'disease': self.disease.pk, **content})
        self.assertEqual(created.status_code, 201)
        fid = created.data['id']
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.post(f'faq-proposals/{fid}/publish/', {'revision': 1, **content}).status_code, 200)
        edited = {**content, 'question': 'Question corrigée', 'answer': 'Réponse corrigée', 'revision': 1}
        for user in [self.patient, self.doctor]:
            self.client.force_authenticate(user)
            self.assertEqual(self.post(f'faq-proposals/{fid}/revise/', edited).status_code, 403)
        self.client.force_authenticate(self.moderator)
        invalid = self.post(f'faq-proposals/{fid}/revise/', {**edited, 'answer': 'patient@example.test'})
        self.assertEqual(invalid.status_code, 400)
        self.assertEqual(self.client.get('/api/v1/faq/').data['count'], 1)
        revised = self.post(f'faq-proposals/{fid}/revise/', edited)
        self.assertEqual(revised.status_code, 200, revised.data)
        self.assertEqual(revised.data['revision'], 2)
        self.assertEqual(self.post(f'faq-proposals/{fid}/revise/', edited).status_code, 400)
        self.client.force_authenticate(self.patient)
        self.assertEqual(self.client.get('/api/v1/faq/').data['count'], 0)
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.post(f'faq-proposals/{fid}/publish/', {'revision': 1, **content}).status_code, 400)
        self.assertEqual(self.post(f'faq-proposals/{fid}/publish/', {**edited, 'revision': 2}).status_code, 200)
        self.client.force_authenticate(self.patient)
        row = self.client.get('/api/v1/faq/').data['results'][0]
        self.assertEqual(row['answer'], 'Réponse corrigée')
        self.assertNotIn('source', row)

    def test_private_document_isolation(self):
        with tempfile.TemporaryDirectory() as directory, override_settings(MEDIA_ROOT=directory):
            file = SimpleUploadedFile('analyse.pdf', b'%PDF-1.4\nmock', content_type='application/pdf')
            response = self.client.post('/api/v1/documents/', {'label': 'Analyse', 'kind': 'lab', 'file': file}, format='multipart')
            self.assertEqual(response.status_code, 201, response.data)
            self.assertNotIn('file', response.data)
            did = response.data['id']
            self.client.force_authenticate(self.other)
            self.assertEqual(self.client.get(f'/api/v1/documents/{did}/download/').status_code, 404)

    def test_anonymous_api_denied(self):
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get('/api/v1/measurements/').status_code, 401)

    def test_moderator_cannot_validate_medical_answer(self):
        qid = self.question()
        self.assign(qid)
        revision = self.post(f'questions/{qid}/draft/', {'text': 'Réponse', 'language': 'fr'}).data['revision']
        self.client.force_authenticate(self.moderator)
        self.assertEqual(self.post(f'questions/{qid}/validate/', {'revision': revision, 'text': 'Réponse'}).status_code, 403)

    def test_refresh_rotation_rejects_reused_token(self):
        self.client.force_authenticate(None)
        jwt = tokens(self.patient)
        self.assertEqual(self.post('auth/refresh/', {'refresh': jwt['refresh']}).status_code, 200)
        self.assertEqual(self.post('auth/refresh/', {'refresh': jwt['refresh']}).status_code, 401)

    def test_password_reset_revokes_previous_access(self):
        jwt = tokens(self.patient)
        self.client.force_authenticate(None)
        response = self.post('auth/password-reset/', {'email': self.patient.email})
        code = re.search(r'\d{6}', mail.outbox[-1].body).group()
        self.assertEqual(self.post('auth/password-reset/confirm/', {'challenge_id': response.data['challenge_id'],
            'code': code, 'password': 'Another-strong-password-234'}).status_code, 200)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + jwt['access'])
        self.assertEqual(self.client.get('/api/v1/auth/me/').status_code, 401)
        self.assertEqual(self.post('auth/refresh/', {'refresh': jwt['refresh']}).status_code, 401)

    def test_moderator_token_without_mfa_denied(self):
        self.client.force_authenticate(None)
        jwt = tokens(self.moderator)
        self.client.credentials(HTTP_AUTHORIZATION='Bearer ' + jwt['access'])
        self.assertEqual(self.client.get('/api/v1/auth/me/').status_code, 401)
        self.assertEqual(self.post('auth/refresh/', {'refresh': jwt['refresh']}).status_code, 401)

    def test_expired_challenge_rejected(self):
        self.client.force_authenticate(None)
        response = self.post('auth/login/', {'email': self.moderator.email, 'password': 'A-long-pass-124'})
        code = re.search(r'\d{6}', mail.outbox[-1].body).group()
        LoginChallenge.objects.filter(pk=response.data['challenge_id']).update(expires_at=timezone.now() - timedelta(seconds=1))
        self.assertEqual(self.post('auth/mfa/verify/', {'challenge_id': response.data['challenge_id'], 'code': code}).status_code, 400)

    def test_only_selected_measurements_visible_to_specialist(self):
        chosen = Measurement.objects.create(patient=self.patient, disease=self.disease, measured_at=timezone.now())
        hidden = Measurement.objects.create(patient=self.patient, disease=self.disease, measured_at=timezone.now())
        response = self.post('questions/', {'text': 'Question', 'disease': self.disease.pk, 'consent': True,
                                          'measurements': [str(chosen.pk)]})
        qid = response.data['id']
        self.assign(qid)
        result = self.client.get(f'/api/v1/questions/{qid}/context/').data
        self.assertEqual([row['id'] for row in result['measurements']], [str(chosen.pk)])
        self.assertNotIn(str(hidden.pk), str(result))

    def test_invalid_timezone_returns_validation_error(self):
        response = self.post('reminders/', {'label': 'Rappel', 'time': '08:00', 'weekdays': [0], 'timezone': '../secret'})
        self.assertEqual(response.status_code, 400)

    def test_future_health_history_rejected(self):
        response = self.post('health-history/', {'label': 'Antécédent', 'kind': 'history',
                                                'occurred_on': (timezone.localdate() + timedelta(days=1)).isoformat()})
        self.assertEqual(response.status_code, 400)

    def test_partial_disease_update_retains_prescription_validation(self):
        asthma = Disease.objects.get(code='asthma')
        association = PatientDisease.objects.create(patient=self.patient, disease=asthma, peak_flow_prescribed=True)
        hypertension = Disease.objects.get(code='hypertension')
        response = self.client.patch(f'/api/v1/patient-diseases/{association.pk}/', {'disease': hypertension.pk}, format='json')
        self.assertEqual(response.status_code, 400)
        association.refresh_from_db()
        self.assertEqual(association.disease_id, asthma.pk)

    def test_smtp_failure_returns_service_unavailable_and_rolls_back(self):
        from unittest.mock import patch
        from smtplib import SMTPException
        self.client.force_authenticate(None)
        with patch('accounts.services.send_mail', side_effect=SMTPException('Sensitive SMTP details')):
            response = self.post('auth/register/', {'privacy_notice_accepted': True, 'privacy_notice_version': '09-08-2026-11-17-v2', 'email': 'smtp@example.test', 'password': 'Strong-password-823'})
        self.assertEqual(response.status_code, 503)
        self.assertNotIn('Sensitive', str(response.data))
        self.assertFalse(User.objects.filter(email='smtp@example.test').exists())

    def test_password_reset_invalidates_pending_mfa(self):
        self.client.force_authenticate(None)
        login = self.post('auth/login/', {'email': self.moderator.email, 'password': 'A-long-pass-124'})
        login_code = re.search(r'\d{6}', mail.outbox[-1].body).group()
        reset = self.post('auth/password-reset/', {'email': self.moderator.email})
        reset_code = re.search(r'\d{6}', mail.outbox[-1].body).group()
        response = self.post('auth/password-reset/confirm/', {'challenge_id': reset.data['challenge_id'],
            'code': reset_code, 'password': 'New-strong-password-823'})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(self.post('auth/mfa/verify/', {'challenge_id': login.data['challenge_id'], 'code': login_code}).status_code, 400)

    def test_email_verification_does_not_reactivate_disabled_verified_user(self):
        from accounts.services import issue_challenge
        from django.db import transaction
        self.patient.is_active = False
        self.patient.save()
        with transaction.atomic():
            challenge = issue_challenge(self.patient, 'verify')
        code = re.search(r'\d{6}', mail.outbox[-1].body).group()
        self.client.force_authenticate(None)
        self.assertEqual(self.post('auth/verify/', {'challenge_id': challenge.pk, 'code': code}).status_code, 200)
        self.patient.refresh_from_db()
        self.assertFalse(self.patient.is_active)

    def test_stale_faq_proposal_hidden_after_new_answer_revision(self):
        qid = self.validated()
        answer = Answer.objects.get(question_id=qid, validated_at__isnull=False)
        self.client.force_authenticate(self.moderator)
        response = self.post('faq-proposals/', {'source': answer.pk, 'disease': self.disease.pk,
            'question': 'Question générale', 'answer': 'Texte général', 'language': 'fr', 'anonymized': True})
        fid = response.data['id']
        self.client.force_authenticate(self.doctor)
        self.post(f'questions/{qid}/draft/', {'text': 'Correction', 'language': 'fr'})
        self.assertEqual(self.client.get(f'/api/v1/faq-proposals/{fid}/').status_code, 404)

    def test_malformed_context_identifier_returns_404(self):
        self.client.force_authenticate(self.doctor)
        self.assertEqual(self.client.get('/api/v1/questions/invalid/context/').status_code, 404)

    def test_missing_private_file_returns_404(self):
        from medical.models import Document
        document = Document.objects.create(patient=self.patient, label='Manquant', kind='lab', file='missing.pdf')
        self.assertEqual(self.client.get(f'/api/v1/documents/{document.pk}/download/').status_code, 404)

    def test_deleted_attachment_between_validation_and_save_rejected(self):
        from medical.models import Document
        from questions.serializers import CreateQuestionSerializer
        from types import SimpleNamespace
        document = Document.objects.create(patient=self.patient, label='Analyse', kind='lab', file='missing.pdf')
        serializer = CreateQuestionSerializer(data={'text': 'Question', 'disease': self.disease.pk, 'consent': True,
            'documents': [str(document.pk)]}, context={'request': SimpleNamespace(user=self.patient)})
        self.assertTrue(serializer.is_valid(), serializer.errors)
        document.delete()
        from rest_framework.exceptions import ValidationError
        with self.assertRaises(ValidationError):
            serializer.save(patient=self.patient)

    def test_unshared_document_delete_removes_private_file(self):
        from medical.models import Document
        with tempfile.TemporaryDirectory() as directory, override_settings(MEDIA_ROOT=directory):
            file = SimpleUploadedFile('analyse.pdf', b'%PDF-1.4\nmock', content_type='application/pdf')
            response = self.client.post('/api/v1/documents/', {'label': 'Analyse', 'kind': 'lab', 'file': file}, format='multipart')
            document = Document.objects.get(pk=response.data['id'])
            storage, name = document.file.storage, document.file.name
            self.assertTrue(storage.exists(name))
            with self.captureOnCommitCallbacks(execute=True):
                self.assertEqual(self.client.delete(f'/api/v1/documents/{document.pk}/').status_code, 204)
            self.assertFalse(storage.exists(name))
