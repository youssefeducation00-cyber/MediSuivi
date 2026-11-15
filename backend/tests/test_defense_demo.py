import io
import json
import tempfile
from pathlib import Path
from django.core.management import call_command, CommandError
from django.test import TestCase, override_settings
from accounts.models import User
from medical.models import DossierCollection
from questions.models import Question


class DefenseDemoTests(TestCase):
    @override_settings(DEBUG=False)
    def test_demo_seed_refuses_production(self):
        with self.assertRaises(CommandError):
            call_command('seed_defense_demo', confirm_local=True)
        self.assertEqual(User.objects.count(), 0)

    @override_settings(DEBUG=True)
    def test_seed_is_explicit_and_never_overwrites_existing_accounts(self):
        with tempfile.TemporaryDirectory() as folder:
            output = str(Path(folder) / 'credentials.json')
            with self.assertRaises(CommandError):
                call_command('seed_defense_demo', output=output)
            call_command('seed_defense_demo', confirm_local=True, output=output, stdout=io.StringIO())
            self.assertEqual(User.objects.count(), 4)
            self.assertEqual(Question.objects.count(), 1)
            self.assertEqual(len(DossierCollection.objects.get(key='measures').records), 21)
            credentials = json.loads(Path(output).read_text(encoding='utf-8'))
            for account in credentials['accounts'].values():
                self.assertTrue(User.objects.get(email=account['email']).check_password(account['password']))
            with self.assertRaises(CommandError):
                call_command('seed_defense_demo', confirm_local=True, output=output)
            self.assertEqual(User.objects.count(), 4)
