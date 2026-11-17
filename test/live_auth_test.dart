import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';

/// Launched by Django LiveServerTestCase on its temporary PostgreSQL database.
void main() {
  const url = String.fromEnvironment('LIVE_AUTH_URL');
  const fixturePath = String.fromEnvironment('LIVE_AUTH_FIXTURE');
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Client Flutter vers Django : inscription, code, JWT, reset et MFA',
    () async {
      HttpOverrides.global = null;
      FlutterSecureStorage.setMockInitialValues({});
      final fixture = jsonDecode(await File(fixturePath).readAsString()) as Map;
      final client = IOClient(HttpClient());
      final auth = AuthService(client: client, baseUrl: url);
      final password = fixture['password'] as String;
      Future<String> codeFor(String email) async {
        final files =
            Directory(fixture['mail_directory'] as String)
                .listSync()
                .whereType<File>()
                .toList()
              ..sort(
                (a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()),
              );
        for (final file in files.reversed) {
          final content = await file.readAsString();
          if (content.contains(email)) {
            final match = RegExp(r'Votre code : (\d{6})').firstMatch(content);
            if (match != null) return match.group(1)!;
          }
        }
        throw StateError('No test email code found.');
      }

      try {
        final patient = fixture['patient'] as String;
        await auth.register({
          'privacy_notice_accepted': true,
          'privacy_notice_version': '09-08-2026-11-17-v2',
          'email': patient,
          'password': password,
          'language': 'fr',
        });
        await auth.verify(await codeFor(patient));
        expect(
          await auth.login(patient, password, professional: false),
          isTrue,
        );
        expect((await auth.me())['role'], 'patient');
        final initialDossier = await auth.dossier();
        final savedDossier = await auth.dossier(
          changes: {
            'revision': initialDossier['revision'],
            'profile': {
              'full_name': 'Patient test',
              'birth_date': '1992-03-15',
            },
            'diseases': ['diabetes'],
            'history': [
              {
                'kind': 'allergy',
                'label': 'Pollen',
                'note': 'Pollen',
                'occurred_on': '2020-03-14',
                'details': {
                  'collection': 'record:Allergies',
                  'record': {'allergen': 'Pollen', 'text': 'Pollen'},
                },
              },
            ],
          },
        );
        expect(savedDossier['profile']['full_name'], 'Patient test');
        await expectLater(
          auth.dossier(
            changes: {
              'revision': initialDossier['revision'],
              'profile': {'full_name': 'Stale write'},
            },
          ),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 409)),
        );
        final restoredDossier = await auth.dossier();
        expect(restoredDossier['diseases'], ['diabetes']);
        expect(
          restoredDossier['history'].single['details']['record']['text'],
          'Pollen',
        );
        SharedPreferences.setMockInitialValues({});
        AuthService.instance = auth;
        final store = AppStore.instance;
        await store.enterAccount();
        await store.savePatientProfile({'Adresse': 'Adresse du test HTTP'});
        await store.add('record:Antécédents familiaux', {
          'relationship': 'Mère',
          'disease': 'Diabète',
          'text': 'Mère : Diabète',
        });
        final afterAddition = await auth.dossier();
        final allergy = (afterAddition['history'] as List).singleWhere(
          (row) => row['kind'] == 'allergy',
        );
        expect(allergy['id'], restoredDossier['history'].single['id']);
        expect(allergy['occurred_on'], '2020-03-14');
        await store.enterAccount();
        expect(store.data['patientProfile']['Adresse'], 'Adresse du test HTTP');
        expect(
          store.list('record:Antécédents familiaux').single['relationship'],
          'Mère',
        );
        await store.add('record:Antécédents médicaux', {
          'text': 'Antécédent du test HTTP',
        });
        await store.add('record:Autres maladies', {
          'text': 'Autre maladie du test HTTP',
        });
        await store.enterAccount();
        expect(
          store.list('record:Antécédents médicaux').single['text'],
          'Antécédent du test HTTP',
        );
        expect(
          store.list('record:Autres maladies').single['text'],
          'Autre maladie du test HTTP',
        );
        await auth.refresh();
        expect((await auth.me())['email'], patient);
        await auth.logout();
        expect(auth.user, isNull);
        final reset = await auth.request(
          'password-reset',
          body: {'email': patient},
        );
        final newPassword = '${password}New1!';
        await auth.request(
          'password-reset/confirm',
          body: {
            'challenge_id': reset['challenge_id'],
            'code': await codeFor(patient),
            'password': newPassword,
          },
        );
        expect(
          await auth.login(patient, newPassword, professional: false),
          isTrue,
        );
        await auth.logout();
        final specialist = fixture['specialist'] as String;
        await auth.register({
          'privacy_notice_accepted': true,
          'privacy_notice_version': '09-08-2026-11-17-v2',
          'email': specialist,
          'password': password,
          'specialty': 'Test',
          'professional_number': 'TEST-ONLY',
          'language': 'fr',
        }, professional: true);
        await auth.verify(await codeFor(specialist));
        await expectLater(
          auth.login(specialist, password, professional: true),
          throwsA(isA<AuthFailure>()),
        );
        final moderator = fixture['moderator'] as String;
        expect(
          await auth.login(moderator, password, professional: true),
          isFalse,
        );
        expect(auth.user, isNull);
        await auth.verify(await codeFor(moderator), mfa: true);
        expect(auth.role, 'moderator');
        await auth.logout();
        expect(
          await auth.login(patient, newPassword, professional: false),
          true,
        );
        final privacy = await auth.api('auth/privacy');
        expect(privacy['account']['email'], patient);
        final exported = await auth.api('auth/data-export');
        expect(exported['account']['email'], patient);
        expect(
          exported['dossier']['profile']['address'],
          'Adresse du test HTTP',
        );
        final changedPassword = '${newPassword}Changed2!';
        await auth.api(
          'auth/change-password',
          body: {
            'current_password': newPassword,
            'new_password': changedPassword,
          },
        );
        await auth.clear();
        expect(
          await auth.login(patient, changedPassword, professional: false),
          true,
        );
        final closed = await auth.api(
          'auth/delete-account',
          body: {'password': changedPassword, 'confirmation': 'SUPPRIMER'},
        );
        expect(closed['purge_after'], isNotNull);
        await expectLater(auth.me(), throwsA(isA<AuthFailure>()));
      } finally {
        client.close();
      }
    },
    skip: url.isEmpty || fixturePath.isEmpty
        ? 'Requires Django test runner with RUN_FLUTTER_AUTH_SMOKE=1'
        : false,
  );
}
