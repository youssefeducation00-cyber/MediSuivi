"""Opt-in Flutter -> real HTTP -> Django -> isolated PostgreSQL workflow."""
import json
import os
import secrets
import shutil
import subprocess
import tempfile
from pathlib import Path
from unittest import skipUnless
from django.conf import settings
from django.core.cache import cache
from django.test import LiveServerTestCase, override_settings
from accounts.models import User


@skipUnless(os.environ.get('RUN_FLUTTER_WORKFLOW_SMOKE') == '1', 'Opt-in connected Flutter workflow')
class ConnectedHTTPTests(LiveServerTestCase):
    def test_flutter_clients_complete_real_moderated_workflow(self):
        # Transactional tests flush reference rows between live-server cases.
        # Rebuild the same catalog migration in this isolated test database.
        import importlib
        from django.apps import apps
        importlib.import_module('medical.migrations.0002_catalog').seed(apps, None)
        password = secrets.token_urlsafe(24) + 'Aa7!'
        accounts = {}
        for key, role in [('patient', 'patient'), ('moderator', 'moderator'), ('doctor', 'specialist'), ('doctor2', 'specialist')]:
            user = User.objects.create_user(f'{key}-{secrets.token_hex(6)}@example.test', password,
                role=role, is_active=True, email_verified=True, professional_verified=role == 'specialist',
                specialty='Test', first_name=key)
            accounts[key] = {'id': user.pk, 'email': user.email}
        root = Path(__file__).resolve().parents[2]
        flutter = shutil.which('flutter')
        self.assertIsNotNone(flutter)
        cache.clear()
        with tempfile.TemporaryDirectory(prefix='medisuivi-workflow-') as folder:
            fixture = Path(folder) / 'fixture.json'
            fixture.write_text(json.dumps({'password': password, 'accounts': accounts,
                'mail_directory': str(Path(folder) / 'mail')}), encoding='utf-8')
            with override_settings(EMAIL_BACKEND='django.core.mail.backends.filebased.EmailBackend', EMAIL_FILE_PATH=str(Path(folder) / 'mail')):
                result = subprocess.run([flutter, 'test', 'test/live_workflow_test.dart',
                    f'--dart-define=LIVE_WORKFLOW_URL={self.live_server_url}/api/v1/',
                    f'--dart-define=LIVE_WORKFLOW_FIXTURE={fixture}'], cwd=root,
                    capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=180)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
