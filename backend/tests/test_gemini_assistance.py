import json
import urllib.error
from unittest.mock import MagicMock, patch
from django.test import SimpleTestCase, override_settings
from questions.ai_assistance import AIUnavailable, available, translate


@override_settings(MEDISUIVI_AI_PROVIDER='gemini', GEMINI_API_KEY='synthetic-key',
                   GEMINI_MODEL='gemini-test')
class GeminiProviderTests(SimpleTestCase):
    def response(self, result):
        response = MagicMock()
        response.__enter__.return_value = response
        response.read.return_value = json.dumps(result).encode()
        return response

    def test_text_only_request_and_private_key_header(self):
        result = {'candidates': [{'finishReason': 'STOP', 'content': {'parts': [
            {'thought': True, 'text': 'Private reasoning'}, {'text': 'نص اختباري'}]}}]}
        with patch('urllib.request.urlopen', return_value=self.response(result)) as network:
            self.assertTrue(available())
            self.assertEqual(translate('Synthetic physician text: 5 mg, no fever.', 'ar'), 'نص اختباري')
        request = network.call_args.args[0]
        self.assertEqual(request.full_url,
                         'https://generativelanguage.googleapis.com/v1beta/models/gemini-test:generateContent')
        self.assertNotIn('synthetic-key', request.full_url)
        self.assertEqual(request.get_header('X-goog-api-key'), 'synthetic-key')
        payload = json.loads(request.data)
        self.assertNotIn('tools', payload)
        self.assertNotIn('cachedContent', payload)
        self.assertEqual(json.loads(payload['contents'][0]['parts'][0]['text']),
                         {'text_to_translate': 'Synthetic physician text: 5 mg, no fever.'})

    def test_rejects_incomplete_blocked_empty_and_malformed_results(self):
        for result in [
            {}, {'candidates': []}, {'promptFeedback': {'blockReason': 'SAFETY'}},
            {'candidates': [{'finishReason': 'MAX_TOKENS', 'content': {'parts': [{'text': 'partial'}]}}]},
            {'candidates': [{'finishReason': 'STOP', 'content': {'parts': []}}]},
            {'candidates': [{'finishReason': 'STOP', 'content': {'parts': [{'text': 'x' * 12001}]}}]},
            {'candidates': [{'finishReason': 'STOP', 'content': {'parts': [{'functionCall': {'name': 'x'}}]}}]},
            {'candidates': None},
        ]:
            with self.subTest(result_type=str(type(result))):
                with patch('urllib.request.urlopen', return_value=self.response(result)):
                    with self.assertRaises(AIUnavailable):
                        translate('Synthetic text', 'fr')

    def test_provider_error_and_quota_never_leak_response_or_credentials(self):
        for code in (400, 401, 403, 429, 500):
            error = urllib.error.HTTPError('https://provider.invalid', code,
                                           'private-provider-error', {}, None)
            with patch('urllib.request.urlopen', side_effect=error):
                with self.assertRaises(AIUnavailable) as caught:
                    translate('Synthetic text', 'ar')
                self.assertNotIn('private-provider-error', str(caught.exception))

    def test_invalid_inputs_and_model_never_send_requests(self):
        with patch('urllib.request.urlopen') as network:
            for text, language in [('', 'ar'), ('text', 'en'), ('x' * 12001, 'fr')]:
                with self.assertRaises(AIUnavailable):
                    translate(text, language)
            with override_settings(GEMINI_MODEL='../other?key=value'):
                self.assertFalse(available())
                with self.assertRaises(AIUnavailable):
                    translate('text', 'fr')
            with override_settings(GEMINI_API_KEY=''):
                self.assertFalse(available())
            network.assert_not_called()
