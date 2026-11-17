import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';

void main() {
  group(
    'Mode démonstration explicite',
    demoTests,
    skip: !AuthService.demoMode
        ? 'Utiliser --dart-define=DEMO_MODE=true'
        : false,
  );
}

void demoTests() {
  for (final scenario in [
    ('/patient-login', 'Se connecter', 'patient'),
    ('/patient-signup', 'Continuer', 'patient'),
    ('/pro-login', 'Se connecter', 'doctor'),
    ('/pro-login', 'Accès modérateur (démo)', 'moderator'),
  ]) {
    testWidgets('Accès sans identifiants : ${scenario.$1} ${scenario.$3}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final store = AppStore.instance;
      await store.load();
      await store.set('language', 'fr');
      store.role = null;
      await tester.pumpWidget(MediSuiviApp(initialRoute: scenario.$1));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);
      await tester.enterText(find.byType(TextField).first, 'demo@exemple.test');
      final secret = find.byType(TextField).last;
      await tester.enterText(secret, 'mot-de-passe-fictif');
      if (scenario.$1 == '/patient-signup') {
        final agreement = find.byKey(const ValueKey('privacy-notice-accepted'));
        await tester.ensureVisible(agreement);
        await tester.tap(agreement);
        await tester.pumpAndSettle();
      }
      final button = find.text(scenario.$2).first;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(store.role, scenario.$3);
      expect(find.text('Accès refusé'), findsNothing);
      expect(find.text('Code de vérification'), findsNothing);
      final key = scenario.$1 == '/pro-login'
          ? 'demoProfessionalProfile'
          : 'demoUserProfile';
      await store.load();
      expect((store.data[key] as Map).values, contains('demo@exemple.test'));
      expect(
        (store.data[key] as Map).values,
        isNot(contains('mot-de-passe-fictif')),
      );
    });
  }
  testWidgets('Profil local modifiable et conservé après rechargement', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final store = AppStore.instance;
    await store.load();
    await store.set('language', 'fr');
    store.role = 'patient';
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient/profile'),
    );
    await tester.pumpAndSettle();
    final inputs = find.byType(TextField);
    await tester.enterText(inputs.at(0), 'Utilisateur Test');
    await tester.enterText(inputs.at(1), 'test@exemple.test');
    await tester.enterText(inputs.at(2), '0600000000');
    await tester.enterText(inputs.at(3), 'Adresse fictive');
    final save = find.text('Enregistrer mon profil');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    await store.load();
    expect(store.data['demoUserProfile']['Nom complet'], 'Utilisateur Test');
    expect(store.data['demoUserProfile']['Adresse'], 'Adresse fictive');
    final open = find.text('Mon profil');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('Utilisateur Test'), findsOneWidget);
    expect(find.text('0600000000'), findsOneWidget);
  });
}
