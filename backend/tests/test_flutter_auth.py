"""Opt-in real Dart client -> Django HTTP contract on the isolated test database."""
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import tempfile
from unittest import skipUnless
from unittest.mock import patch

from django.conf import settings
from django.test import LiveServerTestCase, override_settings
from accounts.models import User


@skipUnless(os.environ.get('RUN_FLUTTER_AUTH_SMOKE') == '1', 'Opt-in Flutter HTTP integration')
class FlutterAuthContractTest(LiveServerTestCase):
    def test_dart_authentication_against_django(self):
        flutter = shutil.which('flutter')
        self.assertIsNotNone(flutter, 'Flutter SDK must be on PATH')
        root = Path(__file__).resolve().parents[2]
        password = secrets.token_urlsafe(24) + 'Aa1!'
        tag = secrets.token_hex(8)
        moderator = f'moderator-{tag}@example.test'
        User.objects.create_user(email=moderator, password=password, role='moderator',
                                 email_verified=True, is_active=True)
        from medical.models import Disease
        Disease.objects.get_or_create(code='diabetes', defaults={'name_fr': 'Diabète', 'name_ar': 'السكري'})
        with tempfile.TemporaryDirectory(prefix='medisuivi-auth-') as directory:
            fixture = Path(directory) / 'fixture.json'
            fixture.write_text(json.dumps({'password': password, 'moderator': moderator,
                'patient': f'patient-{tag}@example.test',
                'specialist': f'specialist-{tag}@example.test',
                'mail_directory': str(Path(directory) / 'mail')}), encoding='utf-8')
            rest = {**settings.REST_FRAMEWORK, 'DEFAULT_THROTTLE_RATES':
                    {'anon': '1000/min', 'user': '1000/min', 'auth': '1000/min'}}
            from django.core.cache import cache
            from rest_framework.throttling import ScopedRateThrottle
            cache.clear()
            with override_settings(EMAIL_BACKEND='django.core.mail.backends.filebased.EmailBackend',
                                   EMAIL_FILE_PATH=str(Path(directory) / 'mail'), REST_FRAMEWORK=rest), \
                    patch.dict(ScopedRateThrottle.THROTTLE_RATES, {'auth': '1000/min'}):
                result = subprocess.run([flutter, 'test', 'test/live_auth_test.dart',
                    f'--dart-define=LIVE_AUTH_URL={self.live_server_url}/api/v1/',
                    f'--dart-define=LIVE_AUTH_FIXTURE={fixture}'], cwd=root,
                    capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=180)
                # Passwords, codes and tokens are never printed by the Dart test.
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
