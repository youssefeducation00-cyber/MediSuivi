"""Stream uploads to a private ClamAV daemon; no cleartext temporary copies."""
import hashlib
import socket
import struct
from django.conf import settings
from django.core.cache import cache
from rest_framework.exceptions import APIException, ValidationError


class ScannerUnavailable(APIException):
    status_code = 503
    default_detail = 'Analyse de sécurité indisponible. Réessayez ultérieurement.'


def check_scanner():
    host = getattr(settings, 'CLAMAV_HOST', '')
    if host:
        with socket.create_connection((host, settings.CLAMAV_PORT), timeout=3) as stream:
            stream.sendall(b'zPING\0')
            reply = b''
            while len(reply) < 16 and not reply.endswith(b'\0'):
                part = stream.recv(16)
                if not part:
                    break
                reply += part
            if reply != b'PONG\0':
                raise RuntimeError('scanner not ready')


def scan_upload(upload):
    host = getattr(settings, 'CLAMAV_HOST', '')
    if not host:
        return  # Development only. Production requires a scanner.
    upload.seek(0)
    try:
        digest = hashlib.sha256()
        for chunk in upload.chunks():
            digest.update(chunk)
        key = 'file-scan:v1:' + digest.hexdigest()
        if cache.get(key) == 'clean':
            return
        upload.seek(0)
        with socket.create_connection((host, settings.CLAMAV_PORT), timeout=10) as stream:
            stream.sendall(b'zINSTREAM\0')
            for chunk in upload.chunks():
                stream.sendall(struct.pack('!I', len(chunk)) + chunk)
            stream.sendall(b'\0\0\0\0')
            reply = b''
            while len(reply) < 4096 and not reply.endswith(b'\0'):
                part = stream.recv(1024)
                if not part:
                    break
                reply += part
        if reply == b'stream: OK\0':
            cache.set(key, 'clean', timeout=3600)
        elif reply.endswith(b' FOUND\0'):
            raise ValidationError('Fichier refusé par le contrôle de sécurité.')
        else:
            raise ScannerUnavailable()
    except (ValidationError, ScannerUnavailable):
        raise
    except Exception:
        # Do not return scanner internals, filenames, signatures or connection URLs.
        raise ScannerUnavailable() from None
    finally:
        upload.seek(0)
