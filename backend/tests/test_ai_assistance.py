import json
from unittest.mock import MagicMock, patch
from django.test import SimpleTestCase, override_settings
from questions.ai_assistance import translate, AIUnavailable


@override_settings(MEDISUIVI_AI_PROVIDER='openai')
class AIProviderTests(SimpleTestCase):
    @override_settings(MEDISUIVI_AI_API_KEY='', MEDISUIVI_AI_MODEL='')
    def test_unconfigured_provider_never_sends_a_request(self):
        with patch('urllib.request.urlopen') as network:
            with self.assertRaises(AIUnavailable):
                translate('Synthetic text', 'ar')
            network.assert_not_called()

    @override_settings(MEDISUIVI_AI_API_KEY='synthetic-test-key', MEDISUIVI_AI_MODEL='test-model')
    def test_provider_uses_stateless_text_only_request_and_rejects_incomplete_output(self):
        response = MagicMock()
        response.__enter__.return_value = response
        response.read.return_value = json.dumps({'status': 'completed', 'output': [
            {'type': 'message', 'content': [{'type': 'output_text', 'text': 'نص اختباري'}]}]}).encode()
        with patch('urllib.request.urlopen', return_value=response) as network:
            self.assertEqual(translate('Synthetic physician text', 'ar'), 'نص اختباري')
            request = network.call_args.args[0]
            self.assertEqual(request.full_url, 'https://api.openai.com/v1/responses')
            payload = json.loads(request.data)
            self.assertFalse(payload['store'])
            self.assertNotIn('tools', payload)
            self.assertEqual(json.loads(payload['input']), {'text_to_translate': 'Synthetic physician text'})
            response.read.return_value = json.dumps({'status': 'incomplete', 'output': []}).encode()
            with self.assertRaises(AIUnavailable):
                translate('Synthetic physician text', 'ar')
