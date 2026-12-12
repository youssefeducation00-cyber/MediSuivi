import 'package:flutter_test/flutter_test.dart';
import 'package:medsuiviv1/core/api_configuration.dart';

void main() {
  test(
    'Web release connects to its public origin, regardless of page route',
    () {
      expect(
        resolveApiUrl(
          override: '',
          web: true,
          release: true,
          android: false,
          page: Uri.parse('https://suivi.example.org/patient/profile?tab=1'),
        ),
        'https://suivi.example.org/api/v1/',
      );
    },
  );

  test(
    'Explicit native API and local emulator development remain supported',
    () {
      expect(
        resolveApiUrl(
          override: 'https://api.example.org/api/v1/',
          web: false,
          release: true,
          android: true,
          page: Uri(),
        ),
        'https://api.example.org/api/v1/',
      );
      expect(
        resolveApiUrl(
          override: '',
          web: false,
          release: false,
          android: true,
          page: Uri(),
        ),
        'http://10.0.2.2:8000/api/v1/',
      );
      expect(
        resolveApiUrl(
          override: '',
          web: false,
          release: false,
          android: true,
          androidEmulator: false,
          page: Uri(),
        ),
        'http://127.0.0.1:8000/api/v1/',
      );
    },
  );

  test(
    'Release refuses cleartext, credentials and ambiguous API addresses',
    () {
      for (final address in [
        'http://example.org/api/v1/',
        'https://user:secret@example.org/',
        'https://example.org/?redirect=x',
        'https://example.org/#x',
        '/api/v1/',
      ]) {
        expect(
          validApiRoot(Uri.parse(address), release: true),
          isFalse,
          reason: address,
        );
      }
      expect(
        validApiRoot(Uri.parse('https://example.org/api/v1/'), release: true),
        isTrue,
      );
      expect(
        validApiRoot(
          Uri.parse('http://localhost:8000/api/v1/'),
          release: false,
        ),
        isTrue,
      );
    },
  );
}
