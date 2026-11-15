import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/ar_catalog.dart';
import 'package:medsuiviv1/core/app_language.dart';
import 'package:medsuiviv1/core/medical_workflow.dart';
import 'package:medsuiviv1/features/specs/screen_registry.dart';
import 'package:medsuiviv1/features/shared/spec_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    store.role = null;
    await store.load();
    store.role = 'patient';
    await store.savePatientDiseases(AppStore.supportedDiseases.toSet());
    store.role = null;
    await store.set('language', 'ar');
  });
  bool untranslated(String text) {
    final cleaned = text.replaceAll(
      RegExp(
        r'MediSuivi|PDF|FR|PRO-\d+|Q-\d+|M-\d+|nom@exemple\.com|motdepasse|mmol/L|mg/dL|g/L|mmHg|L/min|\bmg\b|\bbpm\b',
      ),
      '',
    );
    return RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(cleaned);
  }

  test('Catalogue : chaque texte des écrans possède une traduction arabe', () {
    final texts = <String>{};
    for (final screen in ScreenRegistry.all) {
      texts.add(screen.title);
      if (screen.subtitle != null) texts.add(screen.subtitle!);
      for (final b in screen.blocks) {
        for (final v in [b.title, b.subtitle, b.value]) {
          if (v != null) texts.add(v);
        }
        for (final action in b.actions) {
          texts.add(action.label);
        }
        for (final item in b.items) {
          for (final v in [item.title, item.subtitle, item.value, item.badge]) {
            if (v != null) texts.add(v);
          }
        }
      }
    }
    final missing = texts
        .where((text) => untranslated(arabicText(text)))
        .toList();
    expect(missing, isEmpty, reason: 'Textes non traduits : $missing');
  });
  testWidgets(
    'Tous les écrans de spécification fonctionnent en arabe sur mobile',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final screen in ScreenRegistry.all) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(screen.route),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('fr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: SpecScreen(spec: screen),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: screen.route);
        expect(
          find.text(tx(screen.title)),
          findsOneWidget,
          reason: screen.route,
        );
      }
    },
  );
  Future<void> open(WidgetTester tester, String route) async {
    await tester.pumpWidget(const MediSuiviApp());
    Navigator.of(tester.element(find.text('مرحباً بك'))).pushNamed(route);
    await tester.pumpAndSettle();
  }

  testWidgets('Le sélecteur unique bascule et conserve la langue active', (
    tester,
  ) async {
    await tester.pumpWidget(const MediSuiviApp());
    await tester.pumpAndSettle();
    final french = find.widgetWithText(TextButton, 'Français');
    final arabic = find.widgetWithText(TextButton, 'العربية');
    expect(french, findsOneWidget);
    await tester.ensureVisible(french);
    await tester.tap(french);
    await tester.pumpAndSettle();
    expect(store.data['language'], 'fr');
    expect(arabic, findsOneWidget);
    await tester.ensureVisible(arabic);
    await tester.tap(arabic);
    await tester.pumpAndSettle();
    expect(store.data['language'], 'ar');
    expect(french, findsOneWidget);
    await tester.ensureVisible(find.text('Français'));
    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    expect(store.data['language'], 'fr');
    expect(arabic, findsOneWidget);
  });

  testWidgets(
    'Changement de langue immédiat dans le suivi sans perdre la saisie',
    (tester) async {
      store.role = 'patient';
      await open(tester, '/patient/tracking');
      expect(find.text('متابعاتي'), findsOneWidget);
      expect(find.text('على الريق'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '1,23');
      await tester.tap(find.text('Français'));
      await tester.pumpAndSettle();
      expect(find.text('Mes suivis'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '1,23',
      );
      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();
      expect(find.text('متابعاتي'), findsOneWidget);
      await store.load();
      expect(store.data['language'], 'ar');
    },
  );
  testWidgets('Erreur de mesure en arabe sans message technique', (
    tester,
  ) async {
    store.role = 'patient';
    await open(tester, '/patient/tracking');
    await tester.enterText(find.byType(TextField).first, 'abc');
    await tester.ensureVisible(find.text('حفظ'));
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('يلزم إدخال قيمة رقمية موجبة'), findsOneWidget);
    expect(find.textContaining('Bad state'), findsNothing);
  });
  testWidgets(
    'Une réponse médicale validée n’est pas traduite automatiquement',
    (tester) async {
      final flow = MedicalWorkflow(store);
      store.role = 'patient';
      final id = await flow.submit('Question privée FR', 'Diabète', [], true);
      store.role = 'moderator';
      await flow.moderate(id, 'affectée', 'doctor-demo');
      store.role = 'doctor';
      store.doctorId = 'doctor-demo';
      await flow.draft(id, 'Réponse médicale privée FR', 'fr');
      await flow.validate(
        id,
        flow.getRequest(id)['revision'] as int,
        'Réponse médicale privée FR',
      );
      store.role = 'patient';
      await open(tester, '/patient/request-status');
      await tester.tap(find.text('Question privée FR'));
      await tester.pumpAndSettle();
      expect(find.text('لا توجد إجابة مصادق عليها بلغتك.'), findsOneWidget);
      expect(find.textContaining('Réponse médicale privée FR'), findsNothing);
    },
  );
  testWidgets(
    'Une route professionnelle inconnue affiche une vraie page introuvable en arabe',
    (tester) async {
      store.role = 'doctor';
      await open(tester, '/doctor/inconnue');
      expect(find.text('الصفحة غير موجودة'), findsOneWidget);
    },
  );
}
