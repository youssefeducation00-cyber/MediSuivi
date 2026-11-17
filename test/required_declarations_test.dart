import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/core/dossier_declarations.dart';

void main() {
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    AuthService.instance = AuthService();
    await store.load();
    store.role = 'patient';
  });
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Signup requires fields to be filled before any request', (
    tester,
  ) async {
    var requests = 0;
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        requests++;
        return http.Response('{}', 400);
      }),
    );
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient-signup'),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('privacy-notice-accepted')),
          )
          .value,
      false,
    );
    await tap(tester, find.text('Continuer'));
    expect(requests, 0);
    expect(
      find.textContaining('Remplissez les champs obligatoires'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).at(0), 'test@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'Password123!');
    await tap(tester, find.text('Continuer'));
    expect(requests, 0);
    await tester.enterText(find.byType(TextField).at(2), 'Password123!');
    await tap(tester, find.text('Continuer'));
    expect(requests, 0);
    expect(find.textContaining('Lisez la notice'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('privacy-learn-more')));
    expect(find.text('Vos données personnelles — Loi 09-08'), findsOneWidget);
    expect(find.textContaining('Articles 7, 8 et 9'), findsOneWidget);
    expect(find.text('Youssef.ISSAM@emines.um6p.ma'), findsOneWidget);
    expect(find.textContaining('quatre ans après la suppression du compte'), findsOneWidget);
    await tap(tester, find.text('Fermer'));
    expect(requests, 0);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const ValueKey('privacy-notice-accepted')),
          )
          .value,
      false,
    );
    await tap(tester, find.byKey(const ValueKey('privacy-notice-accepted')));
    await tap(tester, find.text('Continuer'));
    expect(requests, 1);
  });
  testWidgets('Medical profile requires name birth date and sex', (
    tester,
  ) async {
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/general-info'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Patient Test');
    await tap(tester, find.text('Continuer'));
    expect(
      find.textContaining('Remplissez les champs obligatoires'),
      findsOneWidget,
    );
    expect(find.text('Antécédents et allergies'), findsNothing);
  });
  testWidgets('History and treatments require records or explicit absence', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/history-allergies'),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Continuer'));
    expect(
      find.textContaining('Renseignez chaque rubrique ou cochez son absence'),
      findsOneWidget,
    );
    expect(find.text('Mes traitements'), findsNothing);
    for (final entry in dossierDeclarations.entries.where(
      (e) => e.key.startsWith('record:'),
    )) {
      await tap(tester, find.byKey(ValueKey(entry.value.key)));
    }
    await tap(tester, find.text('Continuer'));
    expect(find.text('Mes traitements'), findsOneWidget);
    await tap(tester, find.text('Continuer'));
    expect(
      find.text(
        'Ajoutez un traitement ou cochez « Aucun traitement en cours ».',
      ),
      findsOneWidget,
    );
    await tap(tester, find.byKey(const ValueKey('noCurrentTreatments')));
    await tap(tester, find.text('Continuer'));
    expect(find.text('Configurer mes suivis'), findsOneWidget);
    await store.load();
    for (final declaration in dossierDeclarations.values) {
      expect(store.data[declaration.key], true);
    }
  });
  testWidgets(
    'Explicit absence of proposed diseases allows onboarding and is exclusive',
    (tester) async {
      await tester.pumpWidget(const MediSuiviApp(initialRoute: '/diseases'));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('no-known-diseases')));
      await tap(tester, find.byKey(const ValueKey('disease:Asthme')));
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('no-known-diseases')),
            )
            .value,
        false,
      );
      await tap(tester, find.byKey(const ValueKey('no-known-diseases')));
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('disease:Asthme')),
            )
            .value,
        false,
      );
      await tap(tester, find.text('Continuer'));
      expect(find.text('Mon dossier médical'), findsOneWidget);
      await store.load();
      expect(store.patientDiseases, isEmpty);
      expect(store.data['noKnownDiseases'], true);
      await store.savePatientDiseases({'Asthme'});
      expect(store.data['noKnownDiseases'], false);
    },
  );
  test('Adding records clears every matching absence declaration', () async {
    for (final entry in dossierDeclarations.entries) {
      await store.set(entry.value.key, true);
      await store.editList(
        entry.key,
        (rows) => [
          ...rows,
          {'text': 'Information ajoutée'},
        ],
      );
      expect(store.data[entry.value.key], false);
    }
  });
}
