import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/medical_workflow.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  final flow = MedicalWorkflow(store);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    store.role = null;
    store.doctorId = 'doctor-demo';
    store.moderatorDemoCode = null;
    await store.load();
    store.data.addAll({
      for (final d in AppStore.supportedDiseases)
        'selection:/diseases:$d': true,
    });
  });
  Future<String> assigned() async {
    store.role = 'patient';
    final id = await flow.submit('Question fictive', 'Diabète', [], true);
    store.role = 'moderator';
    await flow.moderate(id, 'affectée', 'doctor-demo');
    store.role = 'doctor';
    return id;
  }

  Future<void> open(WidgetTester tester, String route) async {
    await tester.pumpWidget(const MediSuiviApp());
    Navigator.of(tester.element(find.text('Bienvenue'))).pushNamed(route);
    await tester.pumpAndSettle();
  }

  test(
    'Stockage sécurisé : migration retire la copie en clair après sauvegarde',
    () async {
      SharedPreferences.setMockInitialValues({
        'medisuivi.local.v1': jsonEncode({
          'measures': [
            {'value': 1.1},
          ],
        }),
      });
      await store.load();
      expect(store.list('measures').single['value'], 1.1);
      expect(
        (await SharedPreferences.getInstance()).getString('medisuivi.local.v1'),
        isNull,
      );
      expect(
        await const FlutterSecureStorage().read(key: 'medisuivi.secure.v2'),
        isNotNull,
      );
    },
  );
  test('Écritures simultanées : aucune mesure ou langue perdue', () async {
    await Future.wait([
      store.add('measures', {'value': 1.1}),
      store.add('measures', {'value': 1.2}),
      store.set('language', 'ar'),
    ]);
    await store.load();
    expect(store.list('measures').map((m) => m['value']), [1.1, 1.2]);
    expect(store.data['language'], 'ar');
  });
  test('Données illisibles : signalement sans effacer le stockage', () async {
    const raw = '{"measures": "invalide"}';
    FlutterSecureStorage.setMockInitialValues({'medisuivi.secure.v2': raw});
    await expectLater(store.load(), throwsStateError);
    expect(
      await const FlutterSecureStorage().read(key: 'medisuivi.secure.v2'),
      raw,
    );
  });
  test('F02 : consentement nécessaire pour soumettre', () async {
    store.role = 'patient';
    await expectLater(
      flow.submit('Question', 'Diabète', [], false),
      throwsStateError,
    );
    expect(flow.requests, isEmpty);
  });
  test('F07 : brouillon et traduction restent invisibles au patient', () async {
    final id = await assigned();
    await flow.draft(id, 'Brouillon privé', 'fr');
    store.role = 'patient';
    final view = flow.patientView().single;
    expect(view.containsKey('draft'), isFalse);
    expect(view.containsKey('approved'), isFalse);
    expect(view.containsKey('measures'), isFalse);
  });
  test('Validation exacte, puis correction annule la validation', () async {
    final id = await assigned();
    await flow.draft(id, 'Réponse démo', 'fr');
    await flow.validate(
      id,
      flow.getRequest(id)['revision'] as int,
      'Réponse démo',
    );
    store.role = 'patient';
    expect(
      (flow.patientView().single['approved'] as Map)['text'],
      'Réponse démo',
    );
    store.role = 'doctor';
    await flow.draft(id, 'Version corrigée', 'fr');
    store.role = 'patient';
    expect(flow.patientView().single.containsKey('approved'), isFalse);
  });
  test('Une traduction exige une nouvelle validation', () async {
    final id = await assigned();
    await flow.draft(id, 'Réponse FR', 'fr');
    await flow.validate(
      id,
      flow.getRequest(id)['revision'] as int,
      'Réponse FR',
    );
    await flow.draft(id, 'إجابة تجريبية', 'ar');
    store.role = 'patient';
    expect(flow.patientView().single.containsKey('approved'), isFalse);
  });
  test('Refus de validation si version différente', () async {
    final id = await assigned();
    await flow.draft(id, 'Version exacte', 'fr');
    await expectLater(flow.validate(id, 0, 'Version exacte'), throwsStateError);
    await expectLater(flow.validate(id, 1, 'Autre texte'), throwsStateError);
  });
  test('Révocation bloque l’accès médecin', () async {
    final id = await assigned();
    store.role = 'patient';
    await flow.revoke(id);
    store.role = 'doctor';
    expect(() => flow.authorized(id), throwsStateError);
  });
  test('F06 : rejet motivé obligatoire et journal de précision', () async {
    store.role = 'patient';
    final id = await flow.submit('Question', 'Asthme', [], true);
    store.role = 'moderator';
    await expectLater(flow.moderate(id, 'rejetée', ''), throwsStateError);
    await flow.moderate(id, 'à préciser', 'Quel contexte ?');
    store.role = 'patient';
    await flow.clarify(id, 'Contexte fictif');
    expect(flow.getRequest(id)['status'], 'soumise');
    expect((flow.getRequest(id)['events'] as List).length, 3);
  });
  test(
    'F08 : FAQ exige validation et absence d’identifiant détectable',
    () async {
      store.role = 'doctor';
      await expectLater(
        flow.publishFaq('Question', 'Réponse', 'Diabète', 'fr', false),
        throwsStateError,
      );
      await expectLater(
        flow.publishFaq(
          'patient@example.com',
          'Réponse',
          'Diabète',
          'fr',
          true,
        ),
        throwsStateError,
      );
      store.role = 'moderator';
      await expectLater(
        flow.publishFaq('Question', 'Réponse', 'Diabète', 'fr', true),
        throwsStateError,
      );
    },
  );
  test('F01 : code modérateur de démonstration à usage unique', () {
    expect(store.finishModeratorDemo('6391'), isFalse);
    store.beginModeratorDemo();
    final code = store.moderatorDemoCode!;
    expect(store.finishModeratorDemo('incorrect'), isFalse);
    expect(store.finishModeratorDemo(code), isTrue);
    expect(store.finishModeratorDemo(code), isFalse);
  });
  test('F06 : réaffectation retire l’accès de l’ancien spécialiste', () async {
    final id = await assigned();
    await flow.draft(id, 'Brouillon ancien médecin', 'fr');
    store.role = 'moderator';
    await flow.moderate(id, 'affectée', 'doctor-demo-2');
    expect(flow.moderatorView().single.containsKey('draft'), isFalse);
    expect(flow.moderatorView().single.containsKey('measures'), isFalse);
    store.role = 'doctor';
    expect(() => flow.authorized(id), throwsStateError);
    store.doctorId = 'doctor-demo-2';
    expect(flow.authorized(id)['draft'], '');
  });
  testWidgets('Route professionnelle refusée sans rôle', (tester) async {
    await open(tester, '/doctor/requests');
    expect(find.text('Accès refusé'), findsOneWidget);
  });
  testWidgets('Assistant patient sans réponse médicale directe', (
    tester,
  ) async {
    store.role = 'patient';
    await open(tester, '/patient/chat');
    expect(find.text('Assistant de questions'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Ma question fictive');
    await tester.scrollUntilVisible(
      find.text('Soumettre la question (démo)'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Soumettre la question (démo)'));
    await tester.pumpAndSettle();
    expect(flow.requests, isEmpty);
    await tester.tap(find.byType(CheckboxListTile).last);
    await tester.ensureVisible(find.text('Soumettre la question (démo)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Soumettre la question (démo)'));
    await tester.pumpAndSettle();
    expect(flow.requests.single['status'], 'soumise');
    expect(find.text('Mes demandes'), findsOneWidget);
  });
  testWidgets('Mesure datée, avec unité, sauvegardée après rechargement', (
    tester,
  ) async {
    store.role = 'patient';
    await open(tester, '/patient/add-measure');
    await tester.enterText(find.byType(TextField).first, '1,23');
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    await store.load();
    expect(store.list('measures').single['value'], 1.23);
    expect(store.list('measures').single['unit'], 'g/L');
    expect(store.list('measures').single['date'], isNotEmpty);
  });
  testWidgets('Saisie invalide refusée', (tester) async {
    store.role = 'patient';
    await open(tester, '/patient/add-measure');
    await tester.enterText(find.byType(TextField).first, 'abc');
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(store.list('measures'), isEmpty);
  });
  testWidgets('F03 : hypertension conserve pression, fréquence et unités', (
    tester,
  ) async {
    store.role = 'patient';
    await open(tester, '/patient/hypertension');
    await tester.tap(find.byTooltip('Nouvelle mesure'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '120');
    await tester.enterText(find.byType(TextField).at(1), '80');
    await tester.enterText(find.byType(TextField).at(2), '70');
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final m = store.list('measures').single;
    expect(m['disease'], 'Hypertension');
    expect(m['values']['Systolique']['unit'], 'mmHg');
    expect(m['values']['Fréquence cardiaque']['value'], 70);
  });
  testWidgets('F03 : asthme accepte zéro crise et exclut débit non prescrit', (
    tester,
  ) async {
    store.role = 'patient';
    await open(tester, '/patient/asthma');
    await tester.tap(find.byTooltip('Nouvelle mesure'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Débit expiratoire de pointe (L/min)'),
      findsNothing,
    );
    await tester.enterText(find.byType(TextField).at(0), '0');
    await tester.enterText(find.byType(TextField).at(1), '1');
    await tester.ensureVisible(find.text('Enregistrer'));
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    final m = store.list('measures').single;
    expect(m['values']['Crises']['value'], 0);
    expect(
      (m['values'] as Map).containsKey('Débit expiratoire de pointe'),
      isFalse,
    );
  });
  testWidgets('Navigation accueil depuis l’assistant', (tester) async {
    store.role = 'patient';
    await open(tester, '/patient/chat');
    await tester.tap(find.byTooltip('Accueil'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour'), findsOneWidget);
  });
}
