from django.core.management.base import BaseCommand
from django.utils import timezone
from accounts.models import User
from accounts.lifecycle import purge_account, delete_pending_files


class Command(BaseCommand):
    help = 'Purge des comptes patients fermés après 4 ans. Simulation par défaut ; --execute pour appliquer.'

    def add_arguments(self, parser):
        parser.add_argument('--execute', action='store_true')

    def handle(self, *args, **options):
        now = timezone.now()
        ids = list(User.objects.filter(role='patient', deleted_at__isnull=False,
            purge_after__lte=now, purged_at__isnull=True).values_list('pk', flat=True))
        if not options['execute']:
            self.stdout.write(f'Simulation : {len(ids)} compte(s) à purger. Aucun changement.')
            return
        count = sum(purge_account(pk, now=now) for pk in ids)
        files = delete_pending_files()
        self.stdout.write(self.style.SUCCESS(f'{count} compte(s) purgé(s), {files} fichier(s) supprimé(s).'))
