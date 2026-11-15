// ignore_for_file: invalid_use_of_visible_for_testing_member
// Run with: flutter test tool/design_gallery_test.dart
// Uses isolated mock storage and fictional fixtures, never the user's account.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';

void main() {
  testWidgets(
    'Review filled and empty layouts on mobile, desktop and large text',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      for (final font in {
        'Inter': 'assets/fonts/Inter.ttf',
        'NotoSansArabic': 'assets/fonts/NotoSansArabic.ttf',
        'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      }.entries) {
        await (FontLoader(
          font.key,
        )..addFont(rootBundle.load(font.value))).load();
      }
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = AppStore.instance;
      await store.load();
      final now = DateTime.now();
      final fixture = <String, dynamic>{
        'patientName': 'Nour (démo)',
        'patientProfile': {
          'Nom complet': 'Nour (démo)',
          'Téléphone': '0600000000',
          'Adresse': 'Adresse fictive',
        },
        'selection:/diseases:Diabète': true,
        'selection:/diseases:Hypertension': true,
        'measures': [
          for (var i = 0; i < 8; i++)
            {
              'disease': 'Diabète',
              'value': double.parse((1.0 + (i % 4) * .12).toStringAsFixed(2)),
              'date': now.subtract(Duration(days: i)).toIso8601String(),
              'context': 'À jeun',
            },
        ],
        'treatments': [
          {
            'id': 'demo-treatment',
            'title': 'Traitement de démonstration',
            'dosage': 'Selon ordonnance',
            'active': true,
          },
        ],
        'documents': [
          {'text': 'Document de démonstration', 'date': now.toIso8601String()},
        ],
        'reminders': <Map<String, dynamic>>[],
        'requests': <Map<String, dynamic>>[],
      };
      final routes = [
        '/role',
        '/patient-login',
        '/patient/home',
        '/patient/tracking',
        '/patient/profile',
        '/patient/documents',
        '/patient/treatments',
        '/patient/summary',
        '/doctor/requests',
        '/moderator/queue',
      ];
      for (final layout in [
        ('mobile', const Size(390, 844), 1.0),
        ('desktop', const Size(1440, 1000), 1.0),
        ('large-text', const Size(320, 860), 2.0),
      ]) {
        tester.view.physicalSize = layout.$2;
        tester.platformDispatcher.textScaleFactorTestValue = layout.$3;
        for (final lang in ['fr', 'ar']) {
          for (final route in routes) {
            store.data = {...fixture, 'language': lang};
            store.role = route.startsWith('/doctor/')
                ? 'doctor'
                : route.startsWith('/moderator/')
                ? 'moderator'
                : route == '/role' || route == '/patient-login'
                ? null
                : 'patient';
            final boundaryKey = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: boundaryKey,
                child: MediSuiviApp(
                  key: ValueKey('${layout.$1}-$lang-$route'),
                  initialRoute: route,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '${layout.$1} $lang $route',
            );
            final boundary =
                boundaryKey.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final screenshot = await boundary.toImage();
              final png = await screenshot.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                'build/design-review/gallery/${layout.$1}_${lang}_${route.replaceAll('/', '_')}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(png!.buffer.asUint8List());
              screenshot.dispose();
            });
            if (route == '/patient/tracking') {
              final chartLabel = find.byWidgetPredicate(
                (widget) =>
                    widget is Text && (widget.data?.contains('14') ?? false),
              );
              await tester.ensureVisible(chartLabel.first);
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: 'chart ${layout.$1} $lang',
              );
              await tester.runAsync(() async {
                final screenshot = await boundary.toImage();
                final bytes = await screenshot.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                await File(
                  'build/design-review/gallery/${layout.$1}_${lang}_chart.png',
                ).writeAsBytes(bytes!.buffer.asUint8List());
                screenshot.dispose();
              });
            }
            await tester.pumpWidget(const SizedBox());
            await tester.pumpAndSettle();
          }
        }
      }
    },
  );
}
