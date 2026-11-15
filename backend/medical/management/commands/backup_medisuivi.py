"""Authenticated encrypted export for a small prototype (maximum 128 MiB).

No cleartext dump is written. Runtime JWTs, sessions and login codes are excluded.
"""
import hashlib
import io
import json
import os
import zipfile
from pathlib import Path, PurePosixPath
from cryptography.fernet import Fernet, InvalidToken
from django.core.management import BaseCommand, CommandError, call_command
from django.db import connection, transaction
from medical.models import Document

LIMIT = 128 * 1024 * 1024


def read_archive(path, key):
    try:
        if Path(path).stat().st_size > LIMIT * 2:
            raise CommandError('Archive trop volumineuse pour cet outil de prototype.')
        encrypted = Path(path).read_bytes()
        plain = Fernet(key).decrypt(encrypted)
        with zipfile.ZipFile(io.BytesIO(plain)) as archive:
            if archive.getinfo('manifest.json').file_size > 4 * 1024 * 1024:
                raise CommandError('Manifeste trop volumineux.')
            manifest = json.loads(archive.read('manifest.json'))
            if manifest.get('format') != 'medisuivi-backup-v1':
                raise CommandError('Format inconnu.')
            if set(archive.namelist()) != set(manifest['files']) | {'manifest.json'}:
                raise CommandError('Contenu inattendu dans la sauvegarde.')
            total = 0
            for name, digest in manifest['files'].items():
                if PurePosixPath(name).is_absolute() or '..' in PurePosixPath(name).parts or '\\' in name or ':' in name:
                    raise CommandError('Chemin invalide dans la sauvegarde.')
                total += archive.getinfo(name).file_size
                if total > LIMIT or hashlib.sha256(archive.read(name)).hexdigest() != digest:
                    raise CommandError('Sauvegarde invalide ou trop volumineuse.')
            json.loads(archive.read('database.json'))
        return plain, manifest
    except (InvalidToken, ValueError, KeyError, zipfile.BadZipFile, OSError):
        raise CommandError('Clé incorrecte ou sauvegarde invalide. Aucun contenu restauré.') from None


class Command(BaseCommand):
    help = 'Créer ou vérifier une sauvegarde chiffrée sans modifier les données.'

    def add_arguments(self, parser):
        parser.add_argument('--key-file', required=True)
        parser.add_argument('--create-key', action='store_true')
        parser.add_argument('--output')
        parser.add_argument('--verify')

    def handle(self, *args, **options):
        key_path = Path(options['key_file']).resolve()
        if options['create_key']:
            key_path.parent.mkdir(parents=True, exist_ok=True)
            try:
                with open(key_path, 'xb') as stream:
                    stream.write(Fernet.generate_key())
                os.chmod(key_path, 0o600)
            except FileExistsError:
                raise CommandError('La clé existe déjà ; elle n’a pas été remplacée.') from None
        try:
            key = key_path.read_bytes().strip()
            cipher = Fernet(key)
        except (OSError, ValueError):
            raise CommandError('Clé absente ou invalide. Utilisez un fichier de clé protégé.') from None
        if options['verify']:
            _, manifest = read_archive(options['verify'], key)
            self.stdout.write(f"Sauvegarde authentifiée : {len(manifest['files'])} fichiers vérifiés. Aucune restauration effectuée.")
            return
        if not options['output']:
            raise CommandError('--output est requis pour créer une sauvegarde.')
        output = Path(options['output']).resolve()
        if output == key_path or output.exists():
            raise CommandError('La destination existe déjà ou désigne la clé. Aucun fichier remplacé.')
        fixture = io.StringIO()
        buffer = io.BytesIO()
        hashes = {}
        already_atomic = connection.in_atomic_block
        with transaction.atomic():
            if connection.vendor == 'postgresql' and not already_atomic:
                with connection.cursor() as cursor:
                    cursor.execute('SET TRANSACTION ISOLATION LEVEL REPEATABLE READ')
            call_command('dumpdata', 'auth.group', 'accounts.user', 'medical', 'questions', 'knowledge',
                use_natural_foreign_keys=True, stdout=fixture, verbosity=0)
            database = fixture.getvalue().encode('utf-8')
            total = len(database)
            if total > LIMIT:
                raise CommandError('Sauvegarde trop volumineuse pour cet outil de prototype.')
            with zipfile.ZipFile(buffer, 'w', zipfile.ZIP_DEFLATED) as archive:
                archive.writestr('database.json', database)
                hashes['database.json'] = hashlib.sha256(database).hexdigest()
                for document in Document.objects.all().iterator():
                    name = f'media/{document.file.name}'
                    if PurePosixPath(name).is_absolute() or '..' in PurePosixPath(name).parts or '\\' in name or ':' in name:
                        raise CommandError('Nom de fichier privé invalide.')
                    try:
                        with document.file.open('rb') as stream:
                            content = stream.read(LIMIT + 1)
                    except OSError:
                        raise CommandError('Une pièce jointe est absente ; la sauvegarde a été annulée.') from None
                    total += len(content)
                    if total > LIMIT:
                        raise CommandError('Sauvegarde trop volumineuse pour cet outil de prototype.')
                    archive.writestr(name, content)
                    hashes[name] = hashlib.sha256(content).hexdigest()
                archive.writestr('manifest.json', json.dumps({'format': 'medisuivi-backup-v1', 'files': hashes}))
        encrypted = cipher.encrypt(buffer.getvalue())
        output.parent.mkdir(parents=True, exist_ok=True)
        with open(output, 'xb') as stream:
            stream.write(encrypted)
        self.stdout.write('Sauvegarde chiffrée créée. Conservez la clé séparément sur un emplacement protégé.')
