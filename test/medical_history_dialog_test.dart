import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medsuiviv1/features/shared/medical_history_dialog.dart';
import 'package:medsuiviv1/core/allergen_catalog.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    bool allergy,
    ValueChanged<Map<String, dynamic>> saved,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result = await showDialog<Map<String, dynamic>>(
                  context: context,
                  builder: (_) => MedicalHistoryDialog(allergy: allergy),
                );
                if (result != null) saved(result);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  test('Allergen search ignores accents', () {
    expect(normalizeAllergen('ŒUFS'), 'oeufs');
    expect(normalizeAllergen('Céleri'), 'celeri');
    expect(allergenCatalog.containsKey('Autre allergène (à préciser)'), isTrue);
  });

  testWidgets('Allergy search, selection and structured result', (
    tester,
  ) async {
    Map<String, dynamic>? saved;
    await open(tester, true, (result) => saved = result);
    await tester.enterText(
      find.byKey(const ValueKey('allergy-search')),
      'sesame',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    expect(find.text('Sésame'), findsOneWidget);
    expect(find.text('Lait'), findsNothing);
    await tester.tap(find.text('Sésame'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('reaction')));
    await tester.enterText(find.byKey(const ValueKey('reaction')), 'Urticaire');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(saved?['allergen'], 'Sésame');
    expect(saved?['reaction'], 'Urticaire');
    expect(saved?['confirmation'], 'Non précisée');
  });

  testWidgets('Surgery requires a reason and rejects reversed stay dates', (
    tester,
  ) async {
    Map<String, dynamic>? saved;
    await open(tester, false, (result) => saved = result);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Champ requis.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('name')),
      'Appendicectomie',
    );
    await tester.enterText(
      find.byKey(const ValueKey('start_date')),
      '12/02/2020',
    );
    await tester.enterText(
      find.byKey(const ValueKey('end_date')),
      '10/02/2020',
    );
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.text('La sortie doit suivre l’entrée.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('end_date')),
      '15/02/2020',
    );
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(saved?['kind'], 'surgery');
    expect(saved?['name'], 'Appendicectomie');
    expect(saved?['end_date'], '15/02/2020');
  });
}
