import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';

void main() {
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    AuthService.instance = AuthService();
    await store.load();
    store.role = 'patient';
  });
  Future<void> open(WidgetTester tester, String route) async {
    await tester.pumpWidget(
      MediSuiviApp(key: ValueKey(route), initialRoute: route),
    );
    await tester.pumpAndSettle();
  }

  test(
    'No default disease and explicit choices override legacy measurements',
    () async {
      expect(store.patientDiseases, isEmpty);
      await store.add('measures', {'disease': 'Diabète', 'value': 1.1});
      expect(store.patientDiseases, ['Diabète']);
      await store.savePatientDiseases({'Asthme'});
      await store.load();
      expect(store.patientDiseases, ['Asthme']);
      expect(store.list('measures'), hasLength(1));
    },
  );

  testWidgets(
    'One selected disease appears on home, measures, history and questions',
    (tester) async {
      await store.savePatientDiseases({'Hypertension'});
      for (final route in [
        '/patient/home',
        '/patient/tracking',
        '/patient/history',
        '/patient/ask',
        '/patient/record',
        '/patient/diabetes',
      ]) {
        await open(tester, route);
        expect(find.text('Diabète'), findsNothing, reason: route);
        expect(find.text('Asthme'), findsNothing, reason: route);
        expect(find.text('Hypertension'), findsWidgets, reason: route);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('Adding a second disease preserves the first and the dossier', (
    tester,
  ) async {
    await store.savePatientDiseases({'Diabète'});
    await store.savePatientProfile({'Nom complet': 'Profil conservé'});
    await store.add('measures', {
      'disease': 'Diabète',
      'value': 1.1,
      'date': DateTime.now().toIso8601String(),
    });
    await open(tester, '/patient/home');
    await tester.ensureVisible(find.text('Ajouter une maladie'));
    await tester.tap(find.text('Ajouter une maladie'));
    await tester.pumpAndSettle();
    final old = tester.widget<CheckboxListTile>(
      find.byKey(const ValueKey('disease:Diabète')),
    );
    expect(old.value, isTrue);
    expect(old.onChanged, isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('disease:Asthme')));
    await tester.tap(find.byKey(const ValueKey('disease:Asthme')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('disease:Asthme')),
          )
          .value,
      isTrue,
    );
    await tester.ensureVisible(find.text('Enregistrer mes suivis'));
    await tester.tap(find.text('Enregistrer mes suivis'));
    await tester.pumpAndSettle();
    expect(store.patientDiseases, ['Diabète', 'Asthme']);
    expect(find.text('Diabète'), findsOneWidget);
    expect(find.text('Asthme'), findsOneWidget);
    expect(find.text('Hypertension'), findsNothing);
    await store.load();
    expect(store.patientDiseases, ['Diabète', 'Asthme']);
    expect(store.data['patientProfile']['Nom complet'], 'Profil conservé');
    expect(store.list('measures'), hasLength(1));
    expect(store.data['onboardingRoute'], isNull);
  });

  testWidgets(
    'Signup requires at least one choice and saves multiple choices',
    (tester) async {
      await open(tester, '/diseases');
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Choisissez une maladie ou cochez'),
        findsOneWidget,
      );
      for (final d in ['Hypertension', 'Asthme']) {
        await tester.ensureVisible(find.byKey(ValueKey('disease:$d')));
        await tester.tap(find.byKey(ValueKey('disease:$d')));
      }
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(store.patientDiseases, ['Hypertension', 'Asthme']);
      expect(store.data['onboardingRoute'], '/general-info');
      expect(find.text('Mon dossier médical'), findsOneWidget);
    },
  );

  testWidgets('No selection shows an empty state and an add action', (
    tester,
  ) async {
    await open(tester, '/patient/tracking');
    expect(find.text('Aucune maladie sélectionnée'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('Diabète'), findsNothing);
    expect(find.text('Ajouter une maladie'), findsOneWidget);
  });

  testWidgets(
    'Editing follow-up preferences returns to home without restarting onboarding',
    (tester) async {
      await store.savePatientDiseases({'Asthme'});
      await open(tester, '/patient/home');
      await tester.ensureVisible(find.text('Personnaliser mes suivis'));
      await tester.tap(find.text('Personnaliser mes suivis'));
      await tester.pumpAndSettle();
      expect(find.text('Diabète'), findsNothing);
      await tester.ensureVisible(find.text('Enregistrer mes suivis'));
      await tester.tap(find.text('Enregistrer mes suivis'));
      await tester.pumpAndSettle();
      expect(find.text('Bonjour'), findsOneWidget);
      expect(store.data['onboardingRoute'], isNull);
      expect(store.patientDiseases, ['Asthme']);
    },
  );

  test('Choices are isolated between signed-in accounts', () async {
    final dossiers = <int, Map<String, dynamic>>{};
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        final id = AuthService.instance.user!['id'] as int;
        final dossier = dossiers.putIfAbsent(
          id,
          () => {
            'revision': 0,
            'profile': <String, dynamic>{},
            'diseases': <String>[],
            'history': <Map<String, dynamic>>[],
          },
        );
        if (request.method == 'PATCH') {
          dossier.addAll(jsonDecode(request.body) as Map<String, dynamic>);
          dossier['revision'] = (dossier['revision'] as int) + 1;
        }
        return http.Response(
          jsonEncode(dossier),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    AuthService.instance.user = {'id': 101, 'role': 'patient'};
    await store.enterAccount();
    await store.savePatientDiseases({'Asthme'});
    AuthService.instance.user = {'id': 202, 'role': 'patient'};
    await store.enterAccount();
    expect(store.patientDiseases, isEmpty);
    await store.savePatientDiseases({'Hypertension'});
    AuthService.instance.user = {'id': 101, 'role': 'patient'};
    await store.enterAccount();
    expect(store.patientDiseases, ['Asthme']);
  });
}
