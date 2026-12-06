import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/features/shared/photo_ocr_dialog.dart';

void main() {
  testWidgets('Reads only after consent, using the selected language', (
    tester,
  ) async {
    final oldAuth = AuthService.instance;
    final store = AppStore.instance;
    final oldData = store.data;
    addTearDown(() {
      AuthService.instance = oldAuth;
      store.data = oldData;
    });
    store.data = {'language': 'fr'};
    final requests = <http.Request>[];
    AuthService.instance = AuthService(
      baseUrl: 'http://localhost:8000/api/v1/',
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode({'extraction': 'Exemple', 'translation': 'مثال'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    )..user = {'role': 'patient'};

    final photo = Uint8List.fromList([0xff, 0xd8, 0xff]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPhotoOcrDialog(context, photo),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    final analyze = find.widgetWithText(FilledButton, 'Analyser avec Gemini');
    expect(tester.widget<FilledButton>(analyze).onPressed, isNull);
    expect(requests, isEmpty);

    await tester.tap(find.text('Français'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('العربية').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(analyze);
    await tester.pumpAndSettle();

    final request = requests.single;
    expect(request.url.path, '/api/v1/photo-ocr/');
    expect(jsonDecode(request.body), {
      'image_base64': base64Encode(photo),
      'language': 'ar',
      'consent': true,
    });
    expect(find.text('Exemple'), findsOneWidget);
    expect(find.text('مثال'), findsOneWidget);
  });
}
