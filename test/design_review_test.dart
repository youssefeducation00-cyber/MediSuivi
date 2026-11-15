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
import 'package:medsuiviv1/core/theme/app_colors.dart';

void main() {
  test('Main text and action colors meet 4.5:1 contrast', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + 0.05) / ((x < y ? x : y) + 0.05);
    }

    for (final background in [AppColors.background, AppColors.surface]) {
      for (final foreground in [
        AppColors.textPrimary,
        AppColors.textSecondary,
        AppColors.textTertiary,
      ]) {
        expect(contrast(foreground, background), greaterThanOrEqualTo(4.5));
      }
    }
    expect(
      contrast(Colors.white, AppColors.primary),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AppColors.primary, AppColors.primarySoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AppColors.accent, AppColors.accentSoft),
      greaterThanOrEqualTo(4.5),
    );
  });
  testWidgets('Visual review of core journeys in both languages', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final store = AppStore.instance;
    await store.load();
    store.role = 'patient';
    await store.savePatientDiseases({'Diabète'});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final capture = Platform.environment['DESIGN_REVIEW'];
    if (capture != null) {
      for (final pair in {
        'Inter': 'assets/fonts/Inter.ttf',
        'NotoSansArabic': 'assets/fonts/NotoSansArabic.ttf',
        'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      }.entries) {
        await (FontLoader(
          pair.key,
        )..addFont(rootBundle.load(pair.value))).load();
      }
    }
    for (final language in ['fr', 'ar']) {
      await store.set('language', language);
      for (final route in [
        '/role',
        '/patient-login',
        '/general-info',
        '/tracking-settings',
        '/patient/home',
        '/patient/treatments',
        '/consent',
        '/patient/documents',
        '/patient/diseases',
      ]) {
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MediSuiviApp(
              key: ValueKey('$language$route'),
              initialRoute: route,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$language $route');
        if (capture != null) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              'build/design-review/$capture/${language}_${route.replaceAll('/', '_')}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
      if (capture != null) {
        await store.savePatientDiseases({'Diabète', 'Asthme'});
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MediSuiviApp(
              key: ValueKey('multi-$language'),
              initialRoute: '/patient/home',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Hypertension'), findsNothing);
        expect(
          find.text('Diabète'),
          language == 'ar' ? findsNothing : findsOneWidget,
        );
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File(
            'build/design-review/$capture/${language}__patient_home_multi.png',
          );
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        await store.savePatientDiseases({'Diabète'});
      }
    }
  });
}
