import hashlib
import json
from collections import Counter
from pathlib import Path
from urllib.request import urlopen, Request

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from knowledge.medquad import REVISION, ARCHIVE_SHA256, records_from_zip
from knowledge.models import ImportedFAQ
from medical.models import Disease


class Command(BaseCommand):
    help = 'Import relevant MedQuAD records into the professional reference library; never publishes patient FAQ.'

    def add_arguments(self, parser):
        parser.add_argument('--archive', type=Path)
        parser.add_argument('--dry-run', action='store_true')

    def handle(self, *args, **options):
        path = options['archive'] or settings.BASE_DIR / '.local' / 'medquad' / f'{REVISION}.zip'
        if not path.exists():
            if options['archive']:
                raise CommandError('Archive not found.')
            path.parent.mkdir(parents=True, exist_ok=True)
            temporary = path.with_suffix('.part')
            try:
                request = Request(f'https://codeload.github.com/abachaa/MedQuAD/zip/{REVISION}',
                                  headers={'User-Agent': 'MediSuivi-reference-import'})
                with urlopen(request, timeout=60) as response, temporary.open('wb') as output:
                    total = 0
                    while chunk := response.read(1024 * 1024):
                        total += len(chunk)
                        if total > 50_000_000:
                            raise CommandError('Archive too large.')
                        output.write(chunk)
                temporary.replace(path)
            finally:
                temporary.unlink(missing_ok=True)
        archive_hash = hashlib.sha256(path.read_bytes()).hexdigest()
        if archive_hash != ARCHIVE_SHA256:
            raise CommandError('Archive integrity mismatch: expected the pinned upstream snapshot.')
        try:
            records = list(records_from_zip(path))
        except Exception as exc:
            raise CommandError(f'Invalid archive: {exc}') from exc
        counts = Counter(code for code, _ in records)
        diseases = {d.code: d for d in Disease.objects.filter(code__in=counts)}
        if set(counts) != set(diseases):
            raise CommandError('Seed the asthma, diabetes and hypertension disease catalog first.')
        created = unchanged = 0
        if not options['dry_run']:
            with transaction.atomic():
                for code, values in records:
                    _, new = ImportedFAQ.objects.get_or_create(external_id=values['external_id'],
                        defaults={**values, 'disease': diseases[code]})
                    created += new
                    unchanged += not new
        self.stdout.write(json.dumps({'revision': REVISION,
            'archive_sha256': archive_hash,
            'selected': dict(counts), 'created': created, 'existing_untouched': unchanged,
            'dry_run': options['dry_run'], 'publication': 'none; professional review required'}))
