import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/medical_workflow.dart';
import 'package:medsuiviv1/core/app_language.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.role = 'doctor';
    store.doctorId = 'doctor-demo';
    await store.set('language', 'fr');
  });

  Future<void> open(WidgetTester tester, String route) async {
    await tester.pumpWidget(const MediSuiviApp());
    Navigator.of(tester.element(find.text('Bienvenue'))).pushNamed(route);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Parcours médecin : attribution, contexte, rédaction et validation',
    (tester) async {
      final flow = MedicalWorkflow(store);
      store.role = 'patient';
      final id = await flow.submit('Question du patient', 'Diabète', [
        {
          'value': 1.08,
          'unit': 'g/L',
          'date': '2026-10-01T08:00:00',
          'context': 'À jeun',
        },
      ], true);
      final other = await flow.submit(
        'Question privée autre médecin',
        'Diabète',
        [],
        true,
      );
      store.role = 'moderator';
      await flow.moderate(id, 'affectée', 'doctor-demo');
      await flow.moderate(other, 'affectée', 'doctor-demo-2');
      store.role = 'doctor';
      await open(tester, '/doctor/requests');
      expect(find.text('Question privée autre médecin'), findsNothing);
      await tap(tester, 'Question du patient');
      expect(find.text('Demande attribuée'), findsOneWidget);
      await tap(tester, 'Voir le contexte autorisé');
      expect(find.textContaining('1.08 g/L'), findsOneWidget);
      await tap(tester, 'Rédiger une réponse');
      await tester.enterText(
        find.byType(TextField),
        'Texte relu par le médecin',
      );
      await tap(tester, 'Enregistrer et préparer la validation');
      expect(find.text('Validation finale'), findsOneWidget);
      expect(store.list('requests').first['approved'], isNull);
      await tap(tester, 'Valider et rendre visible au patient');
      expect(
        store.list('requests').first['approved']['text'],
        'Texte relu par le médecin',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Espace médecin vide en arabe et profil accessibles sur mobile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await store.set('language', 'ar');
    await tester.pumpWidget(const MediSuiviApp());
    Navigator.of(tester.element(find.text('مرحباً بك')))
        .pushNamed('/doctor/requests');
    await tester.pumpAndSettle();
    expect(find.text('فضاء الطبيب'), findsOneWidget);
    expect(find.textContaining('لا توجد طلبات'), findsOneWidget);
    final profileIcon = find.text(tx('Profil'));
    await tester.tap(profileIcon);
    await tester.pumpAndSettle();
    expect(find.text('ملف الطبيب'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
