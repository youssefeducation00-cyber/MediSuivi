import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/features/shared/message_text.dart';

void main() {
  testWidgets('A replaced answer ignores its previous translation', (
    tester,
  ) async {
    final previousAuth = AuthService.instance;
    final store = AppStore.instance;
    final previousData = store.data;
    addTearDown(() {
      AuthService.instance = previousAuth;
      store.data = previousData;
    });
    store.data = {'language': 'fr'};

    final responses = {
      1: Completer<http.Response>(),
      2: Completer<http.Response>(),
    };
    AuthService.instance = AuthService(
      baseUrl: 'http://localhost:8000/api/v1/',
      client: MockClient((request) {
        final revision = jsonDecode(request.body)['revision'] as int;
        return responses[revision]!.future;
      }),
    )..user = {'role': 'patient'};

    http.Response translated(String text) => http.Response(
      jsonEncode({'text': text}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    Future<void> show(int revision, String original) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageText(
            questionId: 'question-1',
            original: original,
            revision: revision,
          ),
        ),
      ),
    );

    await show(1, 'الرسالة الأولى');
    await show(2, 'الرسالة الثانية');
    responses[2]!.complete(translated('Écho: الرسالة الثانية'));
    await tester.pumpAndSettle();
    responses[1]!.complete(translated('Ancienne traduction'));
    await tester.pumpAndSettle();

    expect(find.text('Ancienne traduction'), findsNothing);
    final text = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(text.data, 'Écho: الرسالة الثانية');
    expect(text.textDirection, TextDirection.ltr);

    await tester.tap(find.text('Voir l’original'));
    await tester.pumpAndSettle();
    final original = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(original.data, 'الرسالة الثانية');
    expect(original.textDirection, TextDirection.rtl);
  });
}
