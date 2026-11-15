from django.test import SimpleTestCase, override_settings


class LocalCorsTests(SimpleTestCase):
    @override_settings(
        CORS_ALLOWED_ORIGINS=[],
        CORS_ALLOWED_ORIGIN_REGEXES=[
            r'^http://(?:localhost|127\.0\.0\.1|\[::1\]):[0-9]{1,5}$'
        ],
        SECURE_SSL_REDIRECT=False,
    )
    def test_flutter_dynamic_ports_are_allowed_but_external_origins_are_not(self):
        for origin in ['http://localhost:62434', 'http://127.0.0.1:54321', 'http://[::1]:7357']:
            response = self.client.options('/api/v1/auth/register/',
                HTTP_ORIGIN=origin, HTTP_ACCESS_CONTROL_REQUEST_METHOD='POST',
                HTTP_ACCESS_CONTROL_REQUEST_HEADERS='content-type')
            self.assertEqual(response.headers.get('Access-Control-Allow-Origin'), origin)
        for origin in ['https://example.org', 'http://localhost.evil.test:62434',
                       'http://192.168.1.2:62434', 'http://localhost:62434.evil.test']:
            response = self.client.options('/api/v1/auth/register/',
                HTTP_ORIGIN=origin, HTTP_ACCESS_CONTROL_REQUEST_METHOD='POST')
            self.assertNotIn('Access-Control-Allow-Origin', response.headers)

    @override_settings(CORS_ALLOWED_ORIGINS=['https://app.example.org'],
                       CORS_ALLOWED_ORIGIN_REGEXES=[], SECURE_SSL_REDIRECT=False)
    def test_explicit_only_policy_rejects_loopback(self):
        for origin, allowed in [('http://localhost:62434', False),
                                ('https://app.example.org', True)]:
            response = self.client.options('/api/v1/auth/register/',
                HTTP_ORIGIN=origin, HTTP_ACCESS_CONTROL_REQUEST_METHOD='POST')
            self.assertEqual('Access-Control-Allow-Origin' in response.headers, allowed)
