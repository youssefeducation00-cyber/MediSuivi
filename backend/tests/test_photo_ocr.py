import base64
import json
from unittest.mock import MagicMock, patch

from django.test import override_settings
from rest_framework.test import APITestCase

from accounts.models import User


@override_settings(MEDISUIVI_AI_PROVIDER='gemini', GEMINI_API_KEY='synthetic-key',
                   GEMINI_MODEL='gemini-test', GEMINI_PHOTO_OCR_ENABLED=True)
class PhotoOCRTests(APITestCase):
    url = '/api/v1/photo-ocr/'
    photo = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jA6kAAAAASUVORK5CYII='

    def setUp(self):
        self.patient = User.objects.create_user('ocr-patient@example.test', 'Test-password-123', role='patient')
        self.client.force_authenticate(self.patient)

    def post_photo(self, **overrides):
        return self.client.post(self.url, {
            'image_base64': self.photo, 'language': 'ar', 'consent': True, **overrides,
        }, format='json')

    def gemini_response(self, extraction, translation):
        response = MagicMock()
        response.__enter__.return_value = response
        response.read.return_value = json.dumps({'candidates': [{'finishReason': 'STOP', 'content': {
            'parts': [{'text': json.dumps({'extraction': extraction, 'translation': translation})}],
        }}]}).encode()
        return response

    @patch('urllib.request.urlopen')
    def test_only_selected_photo_is_sent_and_both_texts_are_returned(self, network):
        network.return_value = self.gemini_response('Exemple : -5', 'مثال: −٥')
        result = self.post_photo()
        self.assertEqual(result.status_code, 200, result.data)
        self.assertEqual(result.data, {'extraction': 'Exemple : -5', 'translation': 'مثال: −٥'})
        self.assertIn('no-store', result['Cache-Control'])
        request = network.call_args.args[0]
        payload = json.loads(request.data)
        self.assertEqual(payload['contents'], [{'role': 'user', 'parts': [
            {'inlineData': {'mimeType': 'image/png', 'data': self.photo}},
        ]}])
        self.assertEqual(request.get_header('X-goog-api-key'), 'synthetic-key')
        self.assertNotIn('synthetic-key', request.full_url)

    @patch('urllib.request.urlopen')
    def test_consent_permissions_image_type_and_feature_flag_prevent_outbound_calls(self, network):
        self.assertEqual(self.client.post(self.url, {
            'image_base64': self.photo, 'language': 'ar',
        }, format='json').status_code, 400)
        self.assertEqual(self.post_photo(consent=False).status_code, 400)
        self.assertEqual(self.post_photo(language='en').status_code, 400)
        self.assertEqual(self.post_photo(image_base64='!invalid!').status_code, 400)
        pdf = base64.b64encode(b'%PDF-1.4').decode()
        self.assertEqual(self.post_photo(image_base64=pdf).status_code, 400)
        with override_settings(GEMINI_PHOTO_OCR_ENABLED=False):
            self.assertEqual(self.post_photo().status_code, 503)
        self.client.force_authenticate(None)
        self.assertEqual(self.post_photo().status_code, 401)
        self.client.force_authenticate(User(role='moderator'))
        self.assertEqual(self.post_photo().status_code, 403)
        network.assert_not_called()

    @patch('urllib.request.urlopen')
    def test_wrong_numeric_sign_hides_translation_and_keeps_transcription(self, network):
        network.return_value = self.gemini_response('Exemple : -5', 'مثال: +٥')
        response = self.post_photo()
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {'extraction': 'Exemple : -5', 'translation': ''})
