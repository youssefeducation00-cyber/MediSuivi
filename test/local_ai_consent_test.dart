import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/features/shared/local_ai_screen.dart';

void main() {
  testWidgets('MedGemma receives the preview only after consent', (
    tester,
  ) async {
    const channel = MethodChannel('medisuivi/local_ai');
    final calls = <MethodCall>[];
    var timeOut = false;
    final messenger = tester.binding.defaultBinaryMessenger;
    final store = AppStore.instance;
    final originalData = store.data;
    final originalRole = store.role;
    store.role = 'patient';
    store.data = {
      'language': 'fr',
      'patientProfile': {'Nom complet': 'Identité privée'},
      'documents': [
        {'title': 'Document privé'},
      ],
      'selection:/diseases:Asthme': true,
      'record:Allergies': [
        {'allergen': 'Pollen', 'text': 'Note privée'},
      ],
      'treatments': [
        {'title': 'Traitement déclaré', 'dosage': '2 unités'},
        {'title': 'Traitement arrêté', 'active': false},
      ],
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (timeOut && call.method == 'generate') {
        throw PlatformException(code: 'GENERATION_TIMEOUT');
      }
      return switch (call.method) {
        'initialize' => true,
        'generate' => {'text': 'Réponse de test'},
        _ => null,
      };
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      store.role = originalRole;
      store.data = originalData;
    });
    await tester.pumpWidget(const MaterialApp(home: LocalAiScreen()));
    await tester.pumpAndSettle();

    final composer = find.byType(TextField);
    final withDossier = find.text('Envoyer avec mon dossier');
    await tester.enterText(composer, 'Préparer mon rendez-vous.');
    await tester.tap(withDossier);
    await tester.pumpAndSettle();
    expect(find.textContaining('Traitement déclaré'), findsOneWidget);
    expect(calls.map((call) => call.method), ['initialize']);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    expect(calls.last.arguments['message'], 'Préparer mon rendez-vous.');

    await tester.enterText(composer, 'Préparer mon rendez-vous.');
    await tester.tap(withDossier);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autoriser et envoyer'));
    await tester.pumpAndSettle();
    expect(calls.map((call) => call.method), [
      'initialize',
      'generate',
      'generate',
      'reset',
    ]);
    final shared = calls[2].arguments['message'] as String;
    expect(shared, contains('Asthme'));
    expect(shared, contains('Pollen'));
    expect(shared, contains('Traitement déclaré'));
    for (final excluded in [
      'Identité privée',
      'Document privé',
      'Note privée',
      'Traitement arrêté',
    ]) {
      expect(shared, isNot(contains(excluded)));
    }

    await tester.enterText(composer, 'Une autre question.');
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
    expect(calls.last.arguments['message'], 'Une autre question.');

    timeOut = true;
    const retry = 'Préparation avec mon traitement.';
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.enterText(composer, retry);
      await tester.tap(withDossier);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Autoriser et envoyer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Récapitulatif à montrer'), findsOneWidget);
      expect(
        find.textContaining('MedGemma a pris trop de temps'),
        findsOneWidget,
      );
      expect(find.widgetWithText(SelectableText, retry), findsOneWidget);
      expect(calls.last.method, 'reset');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant({TargetPlatform.android}));
}
