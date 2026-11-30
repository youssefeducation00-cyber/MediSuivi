import base64
from unittest.mock import MagicMock, patch
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import SimpleTestCase, override_settings
from rest_framework.exceptions import ValidationError
from medical.file_security import ScannerUnavailable, scan_upload
from medical.serializers import DocumentSerializer
from medical.dossier import DossierWriteSerializer


@override_settings(CLAMAV_HOST='scanner', CLAMAV_PORT=3310)
class FileSecurityTests(SimpleTestCase):
    def setUp(self):
        cache.clear()

    def scan(self, reply):
        connection = MagicMock()
        stream = connection.return_value.__enter__.return_value
        stream.recv.return_value = reply
        return connection, stream

    def test_clean_stream_is_framed_cached_and_rewound(self):
        connection, stream = self.scan(b'stream: OK\0')
        upload = SimpleUploadedFile('document.pdf', b'%PDF-1.4 test')
        with patch('medical.file_security.socket.create_connection', connection):
            DocumentSerializer().validate_file(upload)
            self.assertEqual(upload.tell(), 0)
            scan_upload(upload)
        self.assertEqual(connection.call_count, 1)
        sent = [c.args[0] for c in stream.sendall.call_args_list]
        self.assertEqual(sent[0], b'zINSTREAM\0')
        self.assertEqual(sent[-1], b'\0\0\0\0')

    def test_malware_and_scanner_errors_are_rejected_without_leaking_details(self):
        for reply, exception in [(b'stream: Test.Virus FOUND\0', ValidationError),
                                 (b'secret internal error\0', ScannerUnavailable),
                                 (b'', ScannerUnavailable)]:
            connection, _ = self.scan(reply)
            upload = SimpleUploadedFile('document.pdf', b'%PDF-1.4 test')
            with patch('medical.file_security.socket.create_connection', connection):
                with self.assertRaises(exception) as caught:
                    DocumentSerializer().validate_file(upload)
            self.assertNotIn('secret', str(caught.exception))
            self.assertEqual(upload.tell(), 0)

    def test_network_failure_is_retryable_and_never_accepts_upload(self):
        with patch('medical.file_security.socket.create_connection', side_effect=OSError('private')):
            with self.assertRaises(ScannerUnavailable):
                scan_upload(SimpleUploadedFile('a.pdf', b'%PDF-test'))

    def test_embedded_dossier_documents_cannot_bypass_scanning(self):
        connection, _ = self.scan(b'stream: Test.Virus FOUND\0')
        records = {'documents': [{'text': 'document.pdf',
                                 'fileBase64': base64.b64encode(b'%PDF-1.4 test').decode()}]}
        with patch('medical.file_security.socket.create_connection', connection):
            with self.assertRaises(ValidationError):
                DossierWriteSerializer().validate_collections(records)

    @override_settings(CLAMAV_HOST='')
    def test_development_without_scanner_still_validates_file_signature(self):
        with self.assertRaises(ValidationError):
            DocumentSerializer().validate_file(SimpleUploadedFile('a.pdf', b'not a PDF'))
