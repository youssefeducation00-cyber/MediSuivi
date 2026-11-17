import 'dart:async';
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
import 'package:medsuiviv1/core/medical_workflow.dart';
import 'package:medsuiviv1/core/patient_dossier.dart';
import 'package:medsuiviv1/features/shared/medical_history_dialog.dart';
import 'package:medsuiviv1/features/shared/family_history_dialog.dart';

void main() {
  final store = AppStore.instance;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    AuthService.instance = AuthService();
    await store.load();
    store.role = 'patient';
  });
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester tester,
    Widget dialog,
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
                  builder: (_) => dialog,
                );
                if (result != null) saved(result);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tap(tester, find.text('Open'));
  }

  for (final language in ['fr', 'ar']) {
    testWidgets(
      'Allergy suggestions are immediate and Other is editable: $language',
      (tester) async {
        await store.set('language', language);
        Map<String, dynamic>? saved;
        await open(
          tester,
          const MedicalHistoryDialog(allergy: true),
          (value) => saved = value,
        );
        await tester.enterText(
          find.byKey(const ValueKey('allergy-search')),
          language == 'ar' ? 'سِمْسِم' : '  SESAME  ',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('allergen-option:Sésame')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('allergen-option:Lait')),
          findsNothing,
        );
        await tap(
          tester,
          find.byTooltip(
            language == 'ar' ? 'مسح البحث' : 'Effacer la recherche',
          ),
        );
        expect(
          find.byKey(const ValueKey('allergen-option:Céleri')),
          findsOneWidget,
        );
        final custom = language == 'ar'
            ? 'مادة غير مدرجة'
            : 'Produit personnel non répertorié';
        await tester.enterText(
          find.byKey(const ValueKey('allergy-search')),
          custom,
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            language == 'ar' ? 'لا توجد نتائج.' : 'Aucun résultat.',
          ),
          findsOneWidget,
        );
        await tap(tester, find.byKey(const ValueKey('other-allergen')));
        final input = find.byKey(const ValueKey('specific_allergen'));
        expect(input, findsOneWidget);
        expect(tester.widget<TextFormField>(input).controller!.text, custom);
        final editable = tester.widget<EditableText>(
          find.descendant(of: input, matching: find.byType(EditableText)),
        );
        expect(editable.focusNode.hasFocus, true);
        await tap(tester, find.text(language == 'ar' ? 'حفظ' : 'Enregistrer'));
        expect(saved!['specific_allergen'], custom);
        expect(saved!['allergen'], 'Autre allergène (à préciser)');
      },
    );
  }
  testWidgets(
    'Other with no search requires an exact name and never silently saves an empty value',
    (tester) async {
      Map<String, dynamic>? saved;
      await open(
        tester,
        const MedicalHistoryDialog(allergy: true),
        (value) => saved = value,
      );
      await tap(tester, find.byKey(const ValueKey('other-allergen')));
      expect(find.byKey(const ValueKey('specific_allergen')), findsOneWidget);
      await tap(tester, find.text('Enregistrer'));
      expect(saved, isNull);
      expect(find.text('Champ requis.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('specific_allergen')),
        'Allergène déclaré',
      );
      await tap(tester, find.text('Enregistrer'));
      expect(saved!['specific_allergen'], 'Allergène déclaré');
    },
  );
  testWidgets(
    'Every to-specify allergy opens an input and changing selection removes obsolete custom text',
    (tester) async {
      Map<String, dynamic>? saved;
      await open(
        tester,
        const MedicalHistoryDialog(allergy: true),
        (value) => saved = value,
      );
      await tester.enterText(
        find.byKey(const ValueKey('allergy-search')),
        'parfums',
      );
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.byKey(
          const ValueKey('allergen-option:Parfums / cosmétiques (à préciser)'),
        ),
      );
      expect(find.byKey(const ValueKey('specific_allergen')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('specific_allergen')),
        'Produit précédent',
      );
      await tester.enterText(
        find.byKey(const ValueKey('allergy-search')),
        'sesame',
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('allergen-option:Sésame')));
      expect(find.byKey(const ValueKey('specific_allergen')), findsNothing);
      await tap(tester, find.text('Enregistrer'));
      expect(saved!['allergen'], 'Sésame');
      expect(saved!.containsKey('specific_allergen'), false);
      expect(saved!['text'], isNot(contains('Produit précédent')));
    },
  );
  testWidgets(
    'Other family relationship is focused, required, saved and restored when edited',
    (tester) async {
      Map<String, dynamic>? saved;
      await open(tester, const FamilyHistoryDialog(), (value) => saved = value);
      await tap(tester, find.byKey(const ValueKey('family-other-choice')));
      final custom = find.byType(TextFormField).first;
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: custom, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        true,
      );
      await tap(tester, find.text('Enregistrer'));
      expect(find.text('Précisez ce lien.'), findsOneWidget);
      await tester.enterText(custom, 'Cousin');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Antécédent déclaré',
      );
      await tap(tester, find.text('Enregistrer'));
      expect(saved!['relationship'], 'Cousin');
      await tester.pumpWidget(const SizedBox());
      await open(tester, FamilyHistoryDialog(initial: saved), (_) {});
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byType(DropdownButtonFormField<String>).first,
            )
            .initialValue,
        'Autre',
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        'Cousin',
      );
    },
  );
  testWidgets(
    'FAQ ignores a late search response and clearing restores results',
    (tester) async {
      final delayed = Completer<http.Response>();
      var lateRequested = false;
      http.Response json(dynamic body) => http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      Map<String, dynamic> page(List rows) => {'results': rows, 'next': null};
      Map<String, dynamic> row(String text) => {
        'id': 1,
        'question': text,
        'answer': 'Contenu de test',
        'language': 'fr',
        'published_at': '2026-11-17',
      };
      AuthService.instance = AuthService(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/diseases/')) return json(page([]));
          if (request.url.path.endsWith('/faq/')) {
            final query = request.url.queryParameters['search'];
            if (query == 'lent') {
              lateRequested = true;
              return delayed.future;
            }
            return json(
              page([
                row(query == null ? 'Tout le contenu' : 'Résultat récent'),
              ]),
            );
          }
          return json(page([]));
        }),
      )..user = {'id': 1, 'role': 'patient'};
      await tester.pumpWidget(const MediSuiviApp(initialRoute: '/patient/faq'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'lent');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(lateRequested, true);
      await tester.enterText(find.byType(TextField), 'rapide');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Résultat récent'), findsOneWidget);
      delayed.complete(json(page([row('Ancien résultat')])));
      await tester.pumpAndSettle();
      expect(find.text('Ancien résultat'), findsNothing);
      expect(find.text('Résultat récent'), findsOneWidget);
      await tap(tester, find.byTooltip('Effacer la recherche'));
      expect(find.text('Tout le contenu'), findsOneWidget);
    },
  );
  testWidgets('Medication option reveals and requires the exact name', (
    tester,
  ) async {
    Map<String, dynamic>? saved;
    await open(
      tester,
      const MedicalHistoryDialog(allergy: true),
      (value) => saved = value,
    );
    await tester.enterText(
      find.byKey(const ValueKey('allergy-search')),
      'medicament',
    );
    await tester.pumpAndSettle();
    await tap(
      tester,
      find.byKey(const ValueKey('allergen-option:Médicament (à préciser)')),
    );
    expect(find.byKey(const ValueKey('specific_allergen')), findsOneWidget);
    await tap(tester, find.text('Enregistrer'));
    expect(saved, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('specific_allergen')),
      'Produit déclaré par le patient',
    );
    await tap(tester, find.text('Enregistrer'));
    expect(saved!['specific_allergen'], 'Produit déclaré par le patient');
  });
  for (final role in ['moderator', 'doctor']) {
    testWidgets('Request search supports accents and clearing: $role', (
      tester,
    ) async {
      final flow = MedicalWorkflow(store);
      final first = await flow.submit(
        'Question sur la glycémie',
        'Diabète',
        [],
        true,
      );
      final second = await flow.submit(
        'Question sur les symptômes',
        'Asthme',
        [],
        true,
      );
      expect(first, isNot(second));
      store.role = 'moderator';
      await flow.moderate(first, 'affectée', 'doctor-demo');
      await flow.moderate(second, 'affectée', 'doctor-demo');
      store.role = role;
      store.doctorId = 'doctor-demo';
      await tester.pumpWidget(
        MediSuiviApp(
          initialRoute: role == 'doctor'
              ? '/doctor/requests'
              : '/moderator/queue',
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, ' GLYCEMIE ');
      await tester.pumpAndSettle();
      expect(find.text('Question sur la glycémie'), findsOneWidget);
      expect(find.text('Question sur les symptômes'), findsNothing);
      await tap(tester, find.byTooltip('Effacer la recherche'));
      expect(find.text('Question sur les symptômes'), findsOneWidget);
    });
  }
  testWidgets('Other diseases has an explicit required free-text field', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/history-allergies'),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Autres maladies'));
    expect(find.text('Informations *'), findsOneWidget);
    await tap(tester, find.text('Enregistrer'));
    expect(find.text('Champ obligatoire'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField),
      'Autre maladie déclarée',
    );
    await tap(tester, find.text('Enregistrer'));
    expect(
      store.list('record:Autres maladies').single['text'],
      'Autre maladie déclarée',
    );
  });
  test(
    'Long history notes keep their complete text and a valid API summary',
    () {
      final text = '😀' * 250;
      final rows = PatientDossier.history({
        'record:Autres maladies': [
          {'text': text},
        ],
      });
      expect(rows.single['label'].toString().runes.length, 200);
      expect(rows.single['note'], text);
    },
  );
  testWidgets(
    'Other allergen remains visible above the keyboard on a small screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, const MedicalHistoryDialog(allergy: true), (_) {});
      await tap(tester, find.byKey(const ValueKey('other-allergen')));
      final input = find.byKey(const ValueKey('specific_allergen'));
      expect(input, findsOneWidget);
      expect(tester.getCenter(input).dy, lessThan(500));
      expect(tester.takeException(), isNull);
    },
  );
}
