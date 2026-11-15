import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/care_plan.dart';
import 'package:medsuiviv1/core/medical_workflow.dart';
import 'package:medsuiviv1/core/search_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.role = 'patient';
    await store.savePatientDiseases(AppStore.supportedDiseases.toSet());
  });
  Future<void> open(WidgetTester tester, String route) async {
    await tester.pumpWidget(const MediSuiviApp());
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  test('Recherche tolérante aux accents, aux espaces et aux signes arabes', () {
    expect(matchesSearch('Glycémie après repas', ' GLYCEMIE   repas '), true);
    expect(matchesSearch('glyce\u0301mie', 'glycémie'), true);
    expect(matchesSearch('Œdème', 'oedeme'), true);
    expect(matchesSearch('إِرْتِفَاعُ الضَّغْطِ', 'ارتفاع الضغط'), true);
    expect(matchesSearch('ارتفاع الضغط', 'سكر'), false);
    expect(matchesSearch('Texte conservé', '   '), true);
  });
  testWidgets(
    'Calendrier et heure : annulation sans perte de saisie puis enregistrement',
    (tester) async {
      await open(tester, '/patient/add-measure');
      await tester.enterText(find.byType(TextField).first, '1,25');
      final date = find.byType(TextField).at(1);
      final before = tester.widget<TextField>(date).controller!.text;
      expect(tester.widget<TextField>(date).readOnly, true);
      await tap(tester, date);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(date).controller!.text, before);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '1,25',
      );
      await tap(tester, date);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      final chosen = tester
          .widget<TimePickerDialog>(find.byType(TimePickerDialog))
          .initialTime;
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Enregistrer'));
      final saved = store.list('measures').single;
      final when = DateTime.parse(saved['date'] as String);
      expect(saved['value'], 1.25);
      expect(when.hour, chosen.hour);
      expect(when.minute, chosen.minute);
      expect(when.isAfter(DateTime.now()), false);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Historique : filtre de contexte réversible sans effacer les mesures',
    (tester) async {
      for (final sample in [(1.1, 'À jeun'), (2.2, 'Après repas')]) {
        await store.add('measures', {
          'value': sample.$1,
          'unit': 'g/L',
          'date': DateTime.now().toIso8601String(),
          'context': sample.$2,
        });
      }
      await open(tester, '/patient/history');
      expect(find.text('1.1 g/L'), findsOneWidget);
      expect(find.text('2.2 g/L'), findsOneWidget);
      await tap(tester, find.byType(DropdownButton<String>).at(1));
      await tester.tap(find.text('À jeun').last);
      await tester.pumpAndSettle();
      expect(find.text('1.1 g/L'), findsOneWidget);
      expect(find.text('2.2 g/L'), findsNothing);
      await tap(tester, find.byType(DropdownButton<String>).at(1));
      await tester.tap(find.text('Tous les contextes').last);
      await tester.pumpAndSettle();
      expect(find.text('2.2 g/L'), findsOneWidget);
      expect(store.list('measures').length, 2);
    },
  );
  testWidgets('Traitements : recherche, effacement et filtres actif/inactif', (
    tester,
  ) async {
    final plan = CarePlan(store);
    await plan.saveTreatment(
      name: 'Ordonnance été',
      dosage: 'Selon ordonnance',
      active: true,
    );
    await plan.saveTreatment(
      name: 'Autre traitement',
      dosage: 'Selon ordonnance',
      active: false,
    );
    await open(tester, '/patient/treatments');
    await tester.enterText(find.byType(TextField).first, 'ete');
    await tester.pumpAndSettle();
    expect(find.text('Ordonnance été'), findsOneWidget);
    expect(find.text('Autre traitement'), findsNothing);
    await tap(tester, find.byTooltip('Effacer la recherche'));
    await tap(tester, find.text('Inactifs'));
    expect(find.text('Autre traitement'), findsOneWidget);
    expect(find.text('Ordonnance été'), findsNothing);
    expect(store.list('treatments').length, 2);
  });
  testWidgets('FAQ : recherche sans accent et brouillon toujours invisible', (
    tester,
  ) async {
    for (final validated in [true, false]) {
      await store.add('faq', {
        'question': validated ? 'Comprendre la glycémie' : 'Brouillon glycémie',
        'answer': 'Texte de démonstration',
        'validated': validated,
        'disease': 'Diabète',
        'language': 'fr',
        'at': DateTime.now().toIso8601String(),
      });
    }
    await open(tester, '/patient/faq');
    await tester.enterText(find.byType(TextField), 'glycemie');
    await tester.pumpAndSettle();
    expect(find.text('Comprendre la glycémie'), findsOneWidget);
    expect(find.text('Brouillon glycémie'), findsNothing);
    expect(store.list('faq').first['question'], 'Comprendre la glycémie');
  });
  testWidgets(
    'Modération : recherche par maladie sans accent et espaces ignorés',
    (tester) async {
      await MedicalWorkflow(store)
          .submit('Question de démonstration', 'Diabète', [], true);
      store.role = 'moderator';
      await open(tester, '/moderator/queue');
      await tester.enterText(find.byType(TextField), '  diabete  ');
      await tester.pumpAndSettle();
      expect(find.text('Question de démonstration'), findsOneWidget);
      expect(store.list('requests').single['disease'], 'Diabète');
    },
  );
}
