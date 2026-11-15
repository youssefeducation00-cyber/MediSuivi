import io
import json
import tempfile
import zipfile
from pathlib import Path
from cryptography.fernet import Fernet
from django.core import serializers
from django.core.management import call_command, CommandError
from django.test import TestCase, override_settings
from django.core.files.uploadedfile import SimpleUploadedFile
from accounts.models import User
from medical.models import PatientProfile, Document
from medical.management.commands.backup_medisuivi import read_archive


class BackupTests(TestCase):
    def test_encrypted_export_is_authenticated_and_can_restore_an_isolated_fixture(self):
        user = User.objects.create_user('backup@example.test', 'Tests-only-password-123', email_verified=True)
        profile = PatientProfile.objects.create(user=user, full_name='PRIVATE FIXTURE')
        with tempfile.TemporaryDirectory() as directory:
            key, output = Path(directory) / 'key', Path(directory) / 'encrypted'
            call_command('backup_medisuivi', key_file=str(key), create_key=True, output=str(output), stdout=io.StringIO())
            self.assertNotIn(b'PRIVATE FIXTURE', output.read_bytes())
            raw, manifest = read_archive(output, key.read_bytes())
            self.assertIn('database.json', manifest['files'])
            PatientProfile.objects.filter(pk=profile.pk).update(full_name='Changed')
            with zipfile.ZipFile(io.BytesIO(raw)) as archive:
                for obj in serializers.deserialize('json', archive.read('database.json').decode('utf-8')):
                    obj.save()
            self.assertEqual(PatientProfile.objects.get(pk=profile.pk).full_name, 'PRIVATE FIXTURE')
            with self.assertRaises(CommandError):
                read_archive(output, Fernet.generate_key())
            damaged = bytearray(output.read_bytes()); damaged[-4] ^= 1; output.write_bytes(damaged)
            with self.assertRaises(CommandError):
                read_archive(output, key.read_bytes())

    def test_existing_key_and_backup_are_never_overwritten(self):
        with tempfile.TemporaryDirectory() as directory:
            key, output = Path(directory) / 'key', Path(directory) / 'encrypted'
            call_command('backup_medisuivi', key_file=str(key), create_key=True, output=str(output), stdout=io.StringIO())
            original = key.read_bytes(), output.read_bytes()
            with self.assertRaises(CommandError):
                call_command('backup_medisuivi', key_file=str(key), create_key=True, output=str(output))
            with self.assertRaises(CommandError):
                call_command('backup_medisuivi', key_file=str(key), output=str(output))
            self.assertEqual(original, (key.read_bytes(), output.read_bytes()))

    def test_private_files_are_included_and_missing_files_abort_the_backup(self):
        user = User.objects.create_user('file-backup@example.test', 'Tests-only-password-123', email_verified=True)
        with tempfile.TemporaryDirectory() as directory, override_settings(MEDIA_ROOT=directory):
            document = Document.objects.create(patient=user, label='Fixture', kind='lab', file=SimpleUploadedFile('fixture.pdf', b'%PDF-1.7\nfixture'))
            key, output = Path(directory) / 'key', Path(directory) / 'encrypted'
            call_command('backup_medisuivi', key_file=str(key), create_key=True, output=str(output), stdout=io.StringIO())
            raw, manifest = read_archive(output, key.read_bytes())
            name = f'media/{document.file.name}'
            self.assertIn(name, manifest['files'])
            with zipfile.ZipFile(io.BytesIO(raw)) as archive:
                self.assertEqual(archive.read(name), b'%PDF-1.7\nfixture')
            document.file.delete(save=False)
            missing = Path(directory) / 'missing'
            with self.assertRaises(CommandError):
                call_command('backup_medisuivi', key_file=str(key), output=str(missing), stdout=io.StringIO())
            self.assertFalse(missing.exists())
