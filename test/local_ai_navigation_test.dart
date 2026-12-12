import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medsuiviv1/features/shared/local_ai_screen.dart';

void main() {
  testWidgets('Back closes the assistant during loading and generation', (
    tester,
  ) async {
    const channel = MethodChannel('medisuivi/local_ai');
    final messenger = tester.binding.defaultBinaryMessenger;
    final initialization = Completer<bool>();
    final generation = Completer<Map<String, dynamic>>();
    final calls = <String>[];
    var initializationCount = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'initialize' =>
          ++initializationCount == 1 ? await initialization.future : true,
        'generate' => await generation.future,
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const LocalAiScreen()),
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    );

    Future<void> openAssistant() async {
      await tester.tap(find.text('Ouvrir'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await openAssistant();
    expect(calls, ['initialize']);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir'), findsOneWidget);

    await openAssistant();
    expect(calls, ['initialize']);
    initialization.complete(true);
    await tester.pumpAndSettle();
    expect(calls, ['initialize', 'release', 'initialize']);

    await tester.enterText(find.byType(TextField), 'Bonjour');
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pump();
    expect(calls.last, 'generate');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir'), findsOneWidget);
    expect(calls.last, 'cancel');

    generation.complete({'text': 'Bonjour'});
    await tester.pumpAndSettle();
    expect(calls.last, 'release');
  }, variant: TargetPlatformVariant({TargetPlatform.android}));
}
