import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/io_client.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/core/medical_api.dart';

void main() {
  const url = String.fromEnvironment('LIVE_WORKFLOW_URL');
  const fixturePath = String.fromEnvironment('LIVE_WORKFLOW_FIXTURE');
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Real HTTP: consent, selected attachments, moderation, exact approval, FAQ and revocation',
    () async {
      HttpOverrides.global = null;
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final fixture = jsonDecode(File(fixturePath).readAsStringSync()) as Map;
      final client = IOClient(HttpClient());
      final accounts = fixture['accounts'] as Map;
      final auths = {
        for (final key in ['patient', 'moderator', 'doctor', 'doctor2'])
          key: AuthService(baseUrl: url, client: client),
      };
      Future<String> moderatorCode() async {
        for (final file in Directory(
          fixture['mail_directory'] as String,
        ).listSync().whereType<File>().toList().reversed) {
          final content = file.readAsStringSync();
          if (content.contains(accounts['moderator']['email'] as String)) {
            final match = RegExp(r'Votre code : (\d{6})').firstMatch(content);
            if (match != null) return match.group(1)!;
          }
        }
        throw StateError('Missing synthetic moderator challenge.');
      }

      try {
        for (final entry in auths.entries) {
          final ready = await entry.value.login(
            accounts[entry.key]['email'] as String,
            fixture['password'] as String,
            professional: entry.key != 'patient',
          );
          if (entry.key == 'moderator') {
            expect(ready, false);
            await entry.value.verify(await moderatorCode(), mfa: true);
          } else {
            expect(ready, true);
          }
        }
        final patient = auths['patient']!,
            mod = auths['moderator']!,
            doctor = auths['doctor']!,
            doctor2 = auths['doctor2']!;
        AuthService.instance = patient;
        final store = AppStore.instance;
        await store.load();
        await store.enterAccount();
        await store.savePatientProfile({
          'Nom complet': 'Patient fictif HTTP',
          'Adresse': 'Adresse fictive',
        });
        await store.savePatientDiseases({'Diabète'});
        for (final value in [1.1, 2.2]) {
          await store.add('measures', {
            'disease': 'Diabète',
            'value': value,
            'unit': 'g/L',
            'date': DateTime.now()
                .toUtc()
                .subtract(const Duration(hours: 1))
                .toIso8601String(),
          });
        }
        await store.add('documents', {
          'text': 'selected.pdf',
          'fileBase64': base64Encode(
            utf8.encode('%PDF-1.7\nsynthetic fixture'),
          ),
        });
        await store.add('treatments', {
          'id': 'fixture-treatment',
          'title': 'Traitement fictif',
          'dosage': 'Ordonnance fictive',
        });
        await store.add('reminders', {
          'id': 'fixture-reminder',
          'title': 'Mesure fictive',
          'time': '08:00',
          'recurrence': 'daily',
          'enabled': true,
        });
        FlutterSecureStorage.setMockInitialValues({});
        await store.enterAccount();
        expect(store.data['patientName'], 'Patient fictif HTTP');
        expect(store.list('treatments'), hasLength(1));
        expect(store.list('reminders'), hasLength(1));
        expect(store.list('measures'), hasLength(2));
        final api = MedicalApi(auth: patient);
        final submissionId = MedicalApi.requestId();
        Future<Map<String, dynamic>> submit() => api.submit(
          id: submissionId,
          text: 'Question synthétique HTTP',
          disease: 'Diabète',
          language: 'fr',
          consent: true,
          measurements: [0],
          documents: [0],
        );
        final submitted = await submit();
        final id = submitted['id'] as String;
        expect((await submit())['id'], id);
        expect(
          (await MedicalApi(auth: mod).questions()).single['approved'],
          isNull,
        );
        expect(
          (await mod.apiList('auth/specialists'))
              .any((row) => row['id'] == accounts['doctor']['id']),
          true,
        );
        await mod.api(
          'questions/$id/moderate',
          body: {
            'operation': 'assign',
            'specialist_id': accounts['doctor']['id'],
          },
        );
        await expectLater(
          doctor2.api('questions/$id/context'),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 404)),
        );
        await expectLater(
          mod.api('questions/$id/context'),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 403)),
        );
        final context = await doctor.api('questions/$id/context');
        expect(context['dossier_measurements'], hasLength(1));
        expect(context['dossier_measurements'][0]['value'], 1.1);
        expect(context['dossier_documents'], hasLength(1));
        expect(
          utf8.decode(
            await doctor.apiDownload('questions/$id/snapshot-documents/0'),
          ),
          startsWith('%PDF-1.7'),
        );
        final draft = await doctor.api(
          'questions/$id/draft',
          body: {'text': 'Réponse fictive relue', 'language': 'fr'},
        );
        expect((await patient.api('questions/$id'))['approved'], isNull);
        await expectLater(
          doctor.api(
            'questions/$id/validate',
            body: {'revision': draft['revision'], 'text': 'Wrong version'},
          ),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 400)),
        );
        await doctor.api(
          'questions/$id/validate',
          body: {
            'revision': draft['revision'],
            'text': 'Réponse fictive relue',
          },
        );
        expect(
          (await patient.api('questions/$id'))['approved']['text'],
          'Réponse fictive relue',
        );
        final arabic = await doctor.api(
          'questions/$id/draft',
          body: {'text': 'نص اختباري راجعه الطبيب', 'language': 'ar'},
        );
        expect((await patient.api('questions/$id'))['approved'], isNull);
        await doctor.api(
          'questions/$id/validate',
          body: {
            'revision': arabic['revision'],
            'text': 'نص اختباري راجعه الطبيب',
          },
        );
        expect(
          (await patient.api(
            'questions/$id',
            query: {'language': 'fr'},
          ))['approved'],
          isNull,
        );
        final conversation = 'questions/$id/private-messages';
        await patient.api(conversation, body: {'text': 'Précision du patient'});
        expect(
          (await doctor.apiList(conversation)).single['sender_role'],
          'patient',
        );
        await doctor.api(conversation, body: {'text': 'Suivi du médecin'});
        expect(
          (await patient.apiList(conversation)).first['text'],
          'Suivi du médecin',
        );
        await expectLater(
          mod.apiList(conversation),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 403)),
        );
        final source = await mod.api('questions/$id/faq-source');
        final proposal = await mod.api(
          'faq-proposals',
          body: {
            'source': source['source'],
            'disease': submitted['disease'],
            'question': 'سؤال عام اختباري',
            'answer': 'محتوى عام اصطناعي للمراجعة',
            'language': 'ar',
            'anonymized': true,
            'synonyms': ['متابعة'],
          },
        );
        await doctor.api(
          'faq-proposals/${proposal['id']}/publish',
          body: {
            'revision': proposal['revision'],
            'question': proposal['question'],
            'answer': proposal['answer'],
            'language': 'ar',
            'anonymized': true,
            'synonyms': ['متابعة'],
          },
        );
        expect(
          await patient.apiList(
            'faq',
            query: {'language': 'ar', 'search': 'مُتَابَعَة'},
          ),
          hasLength(1),
        );
        expect(await patient.apiList('questions/notifications'), isNotEmpty);
        await patient.api('questions/$id/revoke', body: {});
        await expectLater(
          doctor.apiList(conversation),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 404)),
        );
        await expectLater(
          doctor.api('questions/$id/context'),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 404)),
        );
        await expectLater(
          doctor.apiDownload('questions/$id/snapshot-documents/0'),
          throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 404)),
        );
        for (final auth in auths.values) {
          await auth.logout();
        }
      } finally {
        client.close();
      }
    },
    skip: url.isEmpty || fixturePath.isEmpty
        ? 'Requires isolated Django runner with RUN_FLUTTER_WORKFLOW_SMOKE=1'
        : false,
  );
}
