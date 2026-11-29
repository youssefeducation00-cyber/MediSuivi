from functools import lru_cache

from django.core.management.base import BaseCommand, CommandError
from django.db import transaction

from knowledge.models import ImportedFAQ


class Command(BaseCommand):
    help = 'Store local Argos translations of imported MedQuAD references.'

    def add_arguments(self, parser):
        parser.add_argument('language', choices=['fr', 'ar'])

    def handle(self, *args, **options):
        try:
            from argostranslate.translate import get_translation_from_codes
        except ImportError as exc:
            raise CommandError('Install argostranslate in the translation environment.') from exc

        language = options['language']
        try:
            engine = get_translation_from_codes('en', language)
        except (AttributeError, ValueError) as exc:
            raise CommandError(f'Install the direct Argos en → {language} model.') from exc
        if engine is None:
            raise CommandError(f'Install the direct Argos en → {language} model.')

        @lru_cache(maxsize=1024)
        def translate(value):
            return '\n'.join(engine.translate(line).strip() if line.strip() else ''
                             for line in value.split('\n')).strip()

        pending = ImportedFAQ.objects.exclude(translations__has_key=language).order_by('pk')
        total = pending.count()
        for index, source in enumerate(pending.iterator(), 1):
            values = {field: translate(getattr(source, field))
                      for field in ('focus', 'question', 'answer')}
            if not all(values.values()):
                raise CommandError(f'Empty translation for reference {source.pk}.')
            with transaction.atomic():
                row = ImportedFAQ.objects.select_for_update().get(pk=source.pk)
                if language not in row.translations:
                    row.translations[language] = values
                    row.save(update_fields=['translations'])
            if index % 10 == 0 or index == total:
                self.stdout.write(f'{language}: {index}/{total}')
                self.stdout.flush()
        self.stdout.write(f'{language}: {total} translation(s) processed.')
