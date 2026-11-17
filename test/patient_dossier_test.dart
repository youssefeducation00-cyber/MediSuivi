import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  late Map<String, dynamic> server;
  late List<Map<String, dynamic>> writes;
  var failWrite = false;

  setUp(() async {
    store.role = null;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await store.load();
    server = {
      'revision': 0,
      'profile': <String, dynamic>{},
      'diseases': <String>[],
      'history': <Map<String, dynamic>>[],
    };
    writes = [];
    failWrite = false;
    AuthService.instance = AuthService(
      baseUrl: 'http://localhost:8000/api/v1/',
      client: MockClient((request) async {
        if (request.method == 'PATCH') {
          if (failWrite) throw http.ClientException('offline');
          final change = jsonDecode(request.body) as Map<String, dynamic>;
          writes.add(change);
          if (change['revision'] != server['revision']) {
            return http.Response(
              jsonEncode({'detail': 'Dossier modifié'}),
              409,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          for (final key in ['profile', 'diseases', 'history']) {
            if (change.containsKey(key)) server[key] = change[key];
          }
          if (change['collections'] is Map) {
            server['collections'] = {
              ...?server['collections'] as Map?,
              ...change['collections'] as Map,
            };
          }
          server['revision'] = (server['revision'] as int) + 1;
        }
        return http.Response(
          jsonEncode(server),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    )..user = {'id': 17, 'role': 'patient', 'email': 'test@example.test'};
  });

  tearDown(() {
    store.role = null;
    const FlutterSecureStorage().unregisterAllListeners();
  });

  test('Medical history and other diseases are saved and reloaded in their own categories', () async {
    await store.enterAccount();
    await store.add('record:Antécédents médicaux', {
      'text': 'Antécédent médical déclaré',
    });
    await store.add('record:Autres maladies', {
      'text': 'Autre maladie déclarée',
    });
    expect(server['history'], hasLength(2));
    expect((server['history'] as List).map((r) => r['kind']), [
      'history',
      'other',
    ]);
    await store.enterAccount();
    expect(
      store.list('record:Antécédents médicaux').single['text'],
      'Antécédent médical déclaré',
    );
    expect(
      store.list('record:Autres maladies').single['text'],
      'Autre maladie déclarée',
    );
    expect(store.list('record:Chirurgies / hospitalisations'), isEmpty);
  });

  test('Previously unsynced medical categories are recovered once without resurrecting later deletions', () async {
    server['revision'] = 5;
    server['collections'] = {
      'preferences': [
        {'noMedicalHistory': true, 'noOtherDiseases': true},
      ],
    };
    final key =
        'medisuivi.account.v1:${Uri.encodeComponent(AuthService.instance.baseUrl)}:17';
    await const FlutterSecureStorage().write(
      key: key,
      value: jsonEncode({
        'dossierRevision': 5,
        'record:Antécédents médicaux': [
          {'text': 'Ancien antécédent local'},
        ],
        'record:Autres maladies': [
          {'text': 'Ancienne maladie locale'},
        ],
      }),
    );
    await store.enterAccount();
    expect(writes, hasLength(1));
    expect(server['history'], hasLength(2));
    final preferences = server['collections']['preferences'].first as Map;
    expect(preferences['additionalHistoryMigrated'], true);
    expect(preferences['noMedicalHistory'], false);
    expect(preferences['noOtherDiseases'], false);
    await store.enterAccount();
    expect(writes, hasLength(1));
    server['history'] = <Map<String, dynamic>>[];
    server['revision'] = (server['revision'] as int) + 1;
    await store.enterAccount();
    expect(writes, hasLength(1));
    expect(store.list('record:Antécédents médicaux'), isEmpty);
    expect(store.list('record:Autres maladies'), isEmpty);
  });

  test('Normal save entry points persist profile, diseases and structured history and reload from server', () async {
    await store.enterAccount();
    await store.savePatientProfile({
      'Nom complet': 'Patient test',
      'Date de naissance': '15/03/1992',
      'Taille (cm)': '172,5',
    });
    await store.savePatientDiseases({'Diabète', 'Asthme'});
    await store.add('record:Antécédents familiaux', {
      'relationship': 'Mère',
      'disease': 'Diabète',
      'text': 'Mère : Diabète',
    });
    expect(server['profile']['birth_date'], '1992-03-15');
    expect(server['profile']['height_cm'], '172.5');
    expect(server['diseases'], ['diabetes', 'asthma']);
    // Simulate a fresh device cache while retaining the account on the server.
    FlutterSecureStorage.setMockInitialValues({});
    await store.enterAccount();
    expect(store.data['patientProfile']['Nom complet'], 'Patient test');
    expect(store.data['patientProfile']['Date de naissance'], '15/03/1992');
    expect(store.patientDiseases, ['Diabète', 'Asthme']);
    expect(
      store.list('record:Antécédents familiaux').single['relationship'],
      'Mère',
    );
  });

  test(
    'Offline and conflicting saves leave the last acknowledged data intact',
    () async {
      await store.enterAccount();
      await store.savePatientProfile({'Nom complet': 'Saved'});
      failWrite = true;
      await expectLater(
        store.savePatientProfile({'Nom complet': 'Offline'}),
        throwsA(isA<AuthFailure>()),
      );
      expect(store.data['patientName'], 'Saved');
      failWrite = false;
      server['revision'] = 2;
      await expectLater(
        store.savePatientProfile({'Nom complet': 'Conflict'}),
        throwsA(isA<AuthFailure>().having((e) => e.status, 'status', 409)),
      );
      expect(store.data['patientName'], 'Saved');
    },
  );

  test(
    'Concurrent form saves serialize against the latest acknowledged revision',
    () async {
      await store.enterAccount();
      await Future.wait([
        store.savePatientProfile({'Nom complet': 'First'}),
        store.savePatientProfile({'Téléphone': '0600000000'}),
      ]);
      expect(writes.map((change) => change['revision']), [0, 1]);
      expect(server['profile']['full_name'], 'First');
      expect(server['profile']['phone'], '0600000000');
    },
  );

  test('Pre-integration data is imported once and its original copy is retained', () async {
    const secure = FlutterSecureStorage();
    final key =
        'medisuivi.account.v1:${Uri.encodeComponent(AuthService.instance.baseUrl)}:17';
    await secure.write(
      key: key,
      value: jsonEncode({
        'patientProfile': {'Nom complet': 'Ancien dossier'},
        'selection:/diseases:Diabète': true,
        'record:Allergies': [
          {'allergen': 'Pollen', 'reaction': 'Éternuements', 'text': 'Pollen'},
        ],
        'onboardingRoute': '/history-allergies',
      }),
    );
    await store.enterAccount();
    expect(server['profile']['full_name'], 'Ancien dossier');
    expect(
      server['history'].single['details']['record']['reaction'],
      'Éternuements',
    );
    expect(store.data['dossierLocalArchive'], isNotNull);
    await store.enterAccount();
    expect(writes, hasLength(1));
    expect(store.patientStartRoute, '/history-allergies');
  });

  test('A local cache failure after server commit does not report a failed save', () async {
    await store.enterAccount();
    const secure = FlutterSecureStorage();
    final key =
        'medisuivi.account.v1:${Uri.encodeComponent(AuthService.instance.baseUrl)}:17';
    secure.registerListener(
      key: key,
      listener: (_) => throw StateError('Cache write failure'),
    );
    await store.add('record:Allergies', {
      'allergen': 'Pollen',
      'text': 'Pollen',
    });
    expect(server['history'], hasLength(1));
    expect(store.list('record:Allergies'), hasLength(1));
    expect(store.data['dossierRevision'], 1);
    await expectLater(store.set('localOnly', true), throwsStateError);
  });

  test('Measurements and reminders are saved to the account', () async {
    await store.enterAccount();
    await store.add('measures', {'value': 1.2, 'date': '2026-01-01'});
    expect(server['collections']['measures'].single['value'], 1.2);
    await store.add('reminders', {'text': 'Rappel'});
    expect(server['collections']['reminders'].single['text'], 'Rappel');
  });

  test(
    'Treatments, reminders and documents survive loss of the device cache',
    () async {
      await store.enterAccount();
      await store.add('treatments', {
        'id': 't1',
        'title': 'Traitement',
        'details': {'dose': '1'},
      });
      await store.add('reminders', {
        'id': 'r1',
        'treatmentId': 't1',
        'time': '08:00',
      });
      await store.add('documents', {
        'text': 'Ordonnance',
        'imageBase64': 'cGhvdG8=',
        'fileBase64': 'cGhvdG8=',
      });
      FlutterSecureStorage.setMockInitialValues({});
      await store.enterAccount();
      expect(store.list('treatments').single['details']['dose'], '1');
      expect(store.list('reminders').single['treatmentId'], 't1');
      expect(store.list('documents').single['imageBase64'], 'cGhvdG8=');
      expect(store.list('documents').single['fileBase64'], 'cGhvdG8=');
      await store.set('treatments', []);
      FlutterSecureStorage.setMockInitialValues({});
      await store.enterAccount();
      expect(store.list('treatments'), isEmpty);
      expect(store.list('documents'), hasLength(1));
    },
  );

  test('Existing local collections import once into an established dossier', () async {
    await store.enterAccount();
    await store.savePatientProfile({'Nom complet': 'Saved'});
    final key =
        'medisuivi.account.v1:${Uri.encodeComponent(AuthService.instance.baseUrl)}:17';
    await const FlutterSecureStorage().write(
      key: key,
      value: jsonEncode({
        ...store.data,
        'treatments': [
          {'id': 'old', 'title': 'Existing'},
        ],
      }),
    );
    await store.enterAccount();
    expect(server['collections']['treatments'].single['id'], 'old');
    final count = writes.length;
    await store.enterAccount();
    expect(writes.length, count);
    expect(store.list('treatments'), hasLength(1));
  });

  test('Personal data, measurements, questions and preferences reload from the account', () async {
    await store.enterAccount();
    await store.savePatientProfile({
      'Nom complet': 'Profil de test',
      'Téléphone': '0600000000',
      'Adresse': 'Adresse de test',
      'Date de naissance': '12/04/1995',
      'Sexe': 'Homme',
      'Groupe sanguin': 'O+',
      'Taille (cm)': '175',
      'Poids (kg)': '70',
    });
    await store.add('measures', {
      'disease': 'Diabète',
      'value': 1.1,
      'date': '2026-01-01',
    });
    await store.add('questions', {'text': 'Question de test'});
    await store.add('requests', {
      'id': 'q1',
      'status': 'pending',
      'text': 'Question',
    });
    await store.set('language', 'ar');
    await store.set('selection:/consent:Partage', true);
    await store.set('form:/patient/profile', {'0': 'Profil de test'});
    FlutterSecureStorage.setMockInitialValues({});
    await store.enterAccount();
    final profile = store.data['patientProfile'] as Map;
    expect(profile['Téléphone'], '0600000000');
    expect(profile['Adresse'], 'Adresse de test');
    expect(profile['Date de naissance'], '12/04/1995');
    expect(profile['Groupe sanguin'], 'O+');
    expect(profile['Poids (kg)'], '70');
    expect(store.list('measures').single['value'], 1.1);
    expect(store.list('questions').single['text'], 'Question de test');
    expect(store.list('requests').single['id'], 'q1');
    expect(store.data['language'], 'ar');
    expect(store.data['selection:/consent:Partage'], true);
    expect(store.data['form:/patient/profile']['0'], 'Profil de test');
    final count = writes.length;
    await store.enterAccount();
    expect(writes.length, count);
  });

  test(
    'Adding history preserves server types, labels, dates and identifiers',
    () async {
      server['revision'] = 3;
      server['history'] = [
        {
          'id': 42,
          'kind': 'other',
          'label': 'Ancien libellé',
          'note': 'Note détaillée',
          'occurred_on': '2020-03-14',
          'details': {},
        },
      ];
      await store.enterAccount();
      await store.add('record:Allergies', {
        'allergen': 'Pollen',
        'text': 'Pollen',
      });
      final original = (server['history'] as List).singleWhere(
        (row) => row['id'] == 42,
      ) as Map;
      expect(original['id'], 42);
      expect(original['kind'], 'other');
      expect(original['label'], 'Ancien libellé');
      expect(original['note'], 'Note détaillée');
      expect(original['occurred_on'], '2020-03-14');
    },
  );

  test(
    'An already connected empty dossier is not imported on every login',
    () async {
      await store.enterAccount();
      await store.enterAccount();
      expect(writes, isEmpty);
      expect(server['revision'], 0);
    },
  );
}
