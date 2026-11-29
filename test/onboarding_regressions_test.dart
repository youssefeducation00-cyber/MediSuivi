import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.role = 'patient';
    AuthService.instance = AuthService();
  });

  testWidgets(
    'No known allergies persists and cannot coexist with an allergy',
    (tester) async {
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/history-allergies'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Aucune allergie connue'));
      await tester.tap(find.text('Aucune allergie connue'));
      await tester.pumpAndSettle();
      expect(store.data['noKnownAllergies'], true);
      await store.load();
      expect(store.data['noKnownAllergies'], true);
      await store.add('record:Allergies', {
        'text': 'Pollen',
        'allergen': 'Pollen',
      });
      await tester.pumpAndSettle();
      expect(store.data['noKnownAllergies'], false);
      final checkbox = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, 'Aucune allergie connue'),
      );
      expect(checkbox.onChanged, isNull);
    },
  );

  test('Only known onboarding routes can be resumed', () async {
    await store.set('onboardingRoute', '/general-info');
    await store.load();
    expect(store.patientStartRoute, '/general-info');
    await store.set('onboardingRoute', '/doctor/requests');
    expect(store.patientStartRoute, '/patient/home');
  });

  testWidgets(
    'Family history validates and saves structured relative details',
    (tester) async {
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/history-allergies'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Antécédents familiaux'));
      await tester.tap(find.text('Antécédents familiaux'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.text('Choisissez le lien de parenté.'), findsOneWidget);
      expect(find.text('Renseignez cet antécédent.'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mère').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'Diabète');
      await tester.enterText(find.byType(TextFormField).at(1), '45');
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'Traitement en cours',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final entry = store.list('record:Antécédents familiaux').single;
      expect(entry['relationship'], 'Mère');
      expect(entry['family_history_type'], 'medical');
      expect(entry['disease'], 'Diabète');
      expect(entry['diagnosis_age'], 45);
      expect(entry['details'], 'Traitement en cours');
      await store.load();
      expect(store.list('record:Antécédents familiaux'), hasLength(1));
    },
  );

  testWidgets('Resend code uses a compact text action', (tester) async {
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/verify-account'),
    );
    await tester.pumpAndSettle();
    final resend = find.text('Renvoyer le code');
    expect(
      find.ancestor(of: resend, matching: find.byType(TextButton)),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: resend, matching: find.byType(ElevatedButton)),
      findsNothing,
    );
  });

  testWidgets('Dossier denies access without a patient role', (tester) async {
    store.role = 'doctor';
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/general-info'));
    await tester.pumpAndSettle();
    expect(find.text('Accès refusé'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Invalid calendar dates cannot advance the dossier', (
    tester,
  ) async {
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/general-info'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Nom Test');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Masculin').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(2), '170');
    await tester.enterText(find.byType(TextField).at(3), '68');
    for (final date in ['31/02/2000', '01/01/2999', '2000-01-01']) {
      await tester.enterText(find.byType(TextField).at(1), date);
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('auth-error')), findsOneWidget);
      expect(find.text('Mon dossier médical'), findsOneWidget);
      expect(store.data['patientProfile'], isNull);
    }
  });

  testWidgets('Valid dossier saves profile and next stage for resuming', (
    tester,
  ) async {
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/general-info'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Nom Test');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Masculin').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '29/02/2000');
    await tester.ensureVisible(find.text('Continuer'));
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('auth-error')), findsOneWidget);
    final height = find.byType(TextField).at(2);
    final weight = find.byType(TextField).at(3);
    await tester.ensureVisible(height);
    await tester.enterText(height, '170');
    await tester.ensureVisible(weight);
    await tester.enterText(weight, '68,5');
    await tester.ensureVisible(find.text('Continuer'));
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await store.load();
    expect(store.patientStartRoute, '/history-allergies');
    expect(store.data['patientProfile']['Nom complet'], 'Nom Test');
    expect(store.data['patientProfile']['Poids (kg)'], '68,5');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient/profile'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nom Test'), findsOneWidget);
    expect(find.text('29/02/2000'), findsOneWidget);
    final email = tester.widget<TextField>(find.byType(TextField).at(1));
    expect(email.readOnly, isTrue);
  });

  testWidgets('Dossier selectors and optional details can be completed later', (
    tester,
  ) async {
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/general-info'));
    await tester.pumpAndSettle();
    expect(find.text('Groupe sanguin'), findsNothing);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    expect(find.text('Masculin'), findsOneWidget);
    await tester.tap(find.text('Féminin'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(ExpansionTile));
    await tester.tap(find.text('Informations facultatives'));
    await tester.pumpAndSettle();
    expect(find.text('Groupe sanguin'), findsOneWidget);
    expect(find.text('Taille (cm) *'), findsOneWidget);
    expect(find.text('Poids (kg) *'), findsOneWidget);
    await tester.ensureVisible(find.byType(ExpansionTile));
    await tester.tap(find.text('Informations facultatives'));
    await tester.pumpAndSettle();
    expect(find.text('Groupe sanguin'), findsNothing);
    await tester.ensureVisible(find.byIcon(Icons.calendar_month_outlined));
    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await tester.pumpAndSettle();
    final picker = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
    expect(picker.lastDate, DateUtils.dateOnly(DateTime.now()));
    expect(find.byType(YearPicker), findsOneWidget);
  });

  testWidgets('Other diabetes type requires and persists its description', (
    tester,
  ) async {
    await store.savePatientDiseases({'Diabète'});
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/tracking-settings'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Précisez le type de diabète'), findsNothing);
    await tester.tap(find.text('Autre'));
    await tester.pumpAndSettle();
    expect(find.text('Précisez le type de diabète'), findsOneWidget);
    await tester.ensureVisible(find.text('Continuer'));
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('auth-error')), findsOneWidget);
    final input = find.byType(TextField).first;
    await tester.ensureVisible(input);
    await tester.enterText(input, 'Type précisé sur mon dossier');
    await tester.ensureVisible(find.text('Continuer'));
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(
      (store.data['form:/tracking-settings'] as Map).values,
      contains('Type précisé sur mon dossier'),
    );
  });

  testWidgets(
    'Tracking only shows selected disease and saves validated details',
    (tester) async {
      await store.set('selection:/diseases:Asthme', true);
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/tracking-settings'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Diabète · Type de diabète'), findsNothing);
      expect(find.text('Hypertension · Rappels de mesure'), findsNothing);
      await tester.ensureVisible(find.text('Détails du suivi médical'));
      await tester.tap(find.text('Détails du suivi médical'));
      await tester.pumpAndSettle();
      expect(find.text('Déclencheurs connus'), findsOneWidget);
      final year = find.byType(TextField).first;
      await tester.ensureVisible(year);
      await tester.enterText(year, '2999');
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('auth-error')), findsOneWidget);
      await tester.ensureVisible(year);
      await tester.enterText(year, '2020');
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      await store.load();
      expect(
        store.data['trackingDetails']['Asthme']['Année du diagnostic'],
        '2020',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/tracking-settings'),
      );
      await tester.pumpAndSettle();
      expect(find.text('2020'), findsOneWidget);
    },
  );

  testWidgets('Tracking starts with no inferred diagnosis or year', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/tracking-settings'),
    );
    await tester.pumpAndSettle();
    expect(find.text('2022'), findsNothing);
    expect(find.text('2024'), findsNothing);
    expect(
      tester
          .widgetList<ChoiceChip>(find.byType(ChoiceChip))
          .any((chip) => chip.selected),
      isFalse,
    );
  });

  testWidgets('Finishing dossier clears resume marker', (tester) async {
    await store.set('onboardingRoute', '/ready');
    AuthService.instance.user = {'id': 1, 'role': 'patient'};
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/ready'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Accéder à MediSuivi'));
    await tester.tap(find.text('Accéder à MediSuivi'));
    await tester.pumpAndSettle();
    await store.load();
    expect(store.patientStartRoute, '/patient/home');
    expect(store.data['onboardingRoute'], isNull);
  });
}
