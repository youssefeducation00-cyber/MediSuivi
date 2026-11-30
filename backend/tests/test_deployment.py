from unittest.mock import patch
from django.core.exceptions import ImproperlyConfigured
from django.test import SimpleTestCase, TestCase, override_settings
from config.deployment_validation import validate_production


class DeploymentConfigurationTests(SimpleTestCase):
    def config(self, **changes):
        values = dict(debug=False, secret_key='abcdefghijklmno0123456789' * 3,
                      hosts=['suivi.example.org'], origins=[],
                      csrf_origins=['https://suivi.example.org'],
                      email_backend='django.core.mail.backends.smtp.EmailBackend',
                      email_host='smtp.example.org', from_email='suivi@example.org',
                      cache_url='redis://cache:6379/0')
        values.update(changes)
        return values

    def test_valid_config_and_fail_closed_insecure_configs(self):
        validate_production(**self.config())
        for changes in [dict(debug=True), dict(secret_key='weak'), dict(hosts=['*']),
                        dict(hosts=['.example.org']), dict(hosts=['localhost']),
                        dict(origins=['http://example.org']),
                        dict(csrf_origins=['https://example.org/path']),
                        dict(origins=['https://user:secret@example.org']),
                        dict(email_host=''), dict(from_email=''),
                        dict(email_backend='django.core.mail.backends.console.EmailBackend'),
                        dict(cache_url=''), dict(cache_url='https://cache')]:
            with self.subTest(changes=changes), self.assertRaises(ImproperlyConfigured):
                validate_production(**self.config(**changes))

    @override_settings(SECURE_SSL_REDIRECT=True,
                       SECURE_PROXY_SSL_HEADER=('HTTP_X_FORWARDED_PROTO', 'https'))
    def test_proxy_https_does_not_redirect_loop(self):
        self.assertEqual(self.client.get('/health/live/').status_code, 301)
        self.assertEqual(self.client.get('/health/live/', HTTP_X_FORWARDED_PROTO='https').status_code, 200)


class ReadinessTests(TestCase):
    def test_anonymous_probes_return_only_status_and_are_not_cached(self):
        for path in ['/health/live/', '/health/ready/']:
            response = self.client.get(path)
            self.assertEqual(response.status_code, 200)
            self.assertEqual(response.json(), {'status': 'ok'})
            self.assertEqual(response['Cache-Control'], 'no-store')
        self.assertEqual(self.client.post('/health/ready/').status_code, 405)

    def test_missing_dependency_has_no_connection_details(self):
        with patch('config.health.cache.set', side_effect=RuntimeError('secret-password')):
            response = self.client.get('/health/ready/')
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json(), {'status': 'unavailable'})
        self.assertNotIn('secret-password', response.content.decode())

    def test_pending_migrations_are_not_ready(self):
        with patch('config.health.MigrationExecutor') as executor:
            executor.return_value.migration_plan.return_value = [('migration', False)]
            self.assertEqual(self.client.get('/health/ready/').status_code, 503)
