import hashlib
import io
import json
import tempfile
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from django.core.management import call_command, CommandError
from rest_framework.test import APITestCase
from accounts.models import User
from knowledge.medquad import disease_code, records_from_zip
from knowledge.models import ImportedFAQ, FAQEntry
from medical.models import Disease


class ReferenceLibraryTests(APITestCase):
    def archive(self, path):
        with ZipFile(path, 'w') as z:
            for index, (focus, collection, answer) in enumerate([
                ('Asthma', '8_NHLBI_QA_XML', 'Original asthma reference.'),
                ('Diabetes Type 2', '5_NIDDK_QA', 'Original diabetes reference.'),
                ('High Blood Pressure', '4_MPlus_Health_Topics_QA', 'Original hypertension reference.'),
                ('Diabetes Insipidus', '5_NIDDK_QA', 'Different disease.'),
                ('Pulmonary Hypertension', '8_NHLBI_QA_XML', 'Different condition.'),
                ('Low Blood Pressure', '4_MPlus_Health_Topics_QA', 'Different condition.'),
                ('Asthma', '10_MPlus_ADAM_QA', 'Restricted collection.'),
                ('Asthma', '8_NHLBI_QA_XML', ''),
            ]):
                z.writestr(f'MedQuAD/{collection}/{index}.xml', f'''<Document source="NIH" url="https://www.nhlbi.nih.gov/health/asthma">
                  <Focus>{focus}</Focus><QAPairs><QAPair pid="1">
                  <Question qid="{index}-1" qtype="information">What is {focus}?</Question>
                  <Answer>{answer}</Answer></QAPair></QAPairs></Document>''')

    def test_filtered_import_idempotent_dry_run_and_no_patient_publication(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'source.zip'
            self.archive(path)
            self.assertEqual([code for code, _ in records_from_zip(path)], ['hypertension', 'diabetes', 'asthma'])
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            with patch('knowledge.management.commands.import_medquad.ARCHIVE_SHA256', digest):
                call_command('import_medquad', archive=path, dry_run=True, stdout=io.StringIO())
                self.assertEqual(ImportedFAQ.objects.count(), 0)
                output = io.StringIO()
                call_command('import_medquad', archive=path, stdout=output)
                self.assertEqual(json.loads(output.getvalue())['created'], 3)
                call_command('import_medquad', archive=path, stdout=io.StringIO())
            self.assertEqual(ImportedFAQ.objects.count(), 3)
            self.assertEqual(FAQEntry.objects.count(), 0)
            for entry in ImportedFAQ.objects.all():
                self.assertEqual(entry.review_status, 'needs_review')
                self.assertEqual(entry.language, 'en')
                self.assertTrue(entry.source_url)
                self.assertIn('CC BY 4.0', entry.attribution)
            with self.assertRaises(CommandError):
                call_command('import_medquad', archive=path, stdout=io.StringIO())

    def test_patients_and_verified_professionals_have_read_only_access(self):
        patient = User.objects.create_user('p@ref.test', 'Password-123', email_verified=True)
        doctor = User.objects.create_user('d@ref.test', 'Password-123', role='specialist',
            email_verified=True, professional_verified=True)
        moderator = User.objects.create_user('m@ref.test', 'Password-123', role='moderator', email_verified=True)
        entry = ImportedFAQ.objects.create(external_id='fixture:1', disease=Disease.objects.get(code='asthma'),
            focus='Asthma', question='What is asthma?', answer='Archive to review.', source_name='NHLBI',
            source_url='https://www.nhlbi.nih.gov/health/asthma', dataset_revision='0'*40,
            source_file='fixture.xml', attribution='CC BY 4.0', content_sha256='a'*64)
        entry.translations = {
            'fr': {'focus': 'Asthme', 'question': 'Qu’est-ce que l’asthme ?', 'answer': 'Fiche à relire.'},
            'ar': {'focus': 'الربو', 'question': 'ما هو الربو؟', 'answer': 'بطاقة للمراجعة.'},
        }
        entry.save(update_fields=['translations'])
        endpoint = '/api/v1/reference-library/'
        self.assertEqual(self.client.get(endpoint).status_code, 401)
        self.client.force_authenticate(patient)
        self.assertEqual(self.client.get(f'{endpoint}{entry.pk}/').status_code, 200)
        for language, keyword in [('fr', 'asthme'), ('ar', 'الربو')]:
            translated = self.client.get(endpoint, {'language': language, 'search': keyword})
            self.assertEqual(translated.status_code, 200)
            row = translated.data['results'][0]
            self.assertEqual(row['language'], language)
            self.assertEqual(row['question'], entry.translations[language]['question'])
            self.assertEqual(row['answer'], entry.translations[language]['answer'])
            self.assertEqual(row['source_url'], entry.source_url)
        self.assertEqual(self.client.get(endpoint, {'language': 'xx'}).status_code, 400)
        self.assertEqual(self.client.get('/api/v1/faq/').data['count'], 0)
        for reader in [patient, doctor, moderator]:
            self.client.force_authenticate(reader)
            result = self.client.get(endpoint, {'disease': 'asthma', 'search': 'asthma'})
            self.assertEqual(result.status_code, 200)
            self.assertEqual(result.data['count'], 1)
            self.assertEqual(result.data['results'][0]['source_url'], entry.source_url)
            self.assertEqual(self.client.get(endpoint, {'disease': 'diabetes'}).data['count'], 0)
            self.assertEqual(self.client.get(endpoint, {'search': 'x'*201}).status_code, 400)
            self.assertEqual(self.client.post(endpoint, {}).status_code, 405)
            self.assertEqual(self.client.patch(f'{endpoint}{entry.pk}/', {'review_status': 'validated'}).status_code, 405)
        doctor.professional_verified = False
        doctor.save()
        self.client.force_authenticate(doctor)
        self.assertEqual(self.client.get(endpoint).status_code, 403)

    def test_distinguishes_conditions_and_rejects_external_xml_entities(self):
        for focus in ['Diabetes Insipidus', 'Pulmonary Hypertension', 'Low Blood Pressure', 'Cancer']:
            self.assertIsNone(disease_code(focus))
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'unsafe.zip'
            with ZipFile(path, 'w') as z:
                z.writestr('MedQuAD/5_NIDDK_QA/a.xml', '<!DOCTYPE x [<!ENTITY x SYSTEM "file:///secret">]><Document/>')
            with self.assertRaises(ValueError):
                list(records_from_zip(path))
