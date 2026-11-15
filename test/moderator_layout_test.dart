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
import 'package:medsuiviv1/core/app_language.dart';
import 'package:medsuiviv1/core/widgets/ms_bottom_nav.dart';
import 'package:medsuiviv1/core/theme/app_colors.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Modération : libellés visibles, navigation et marges sur mobile',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final store = AppStore.instance;
      await store.load();
      store.role = 'moderator';
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final capture = Platform.environment['FIGMA_REVIEW'] == '1';
      if (capture) {
        for (final entry in {
          'Inter': 'assets/fonts/Inter.ttf',
          'NotoSansArabic': 'assets/fonts/NotoSansArabic.ttf',
          'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
        }.entries) {
          await (FontLoader(
            entry.key,
          )..addFont(rootBundle.load(entry.value))).load();
        }
      }
      for (final size in [const Size(532, 922), const Size(360, 800)]) {
        tester.view.physicalSize = size;
        for (final language in ['fr', 'ar']) {
          await store.set('language', language);
          for (final scale in [1.0, 1.5, 2.0]) {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            final screenshotKey = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: screenshotKey,
                child: MediSuiviApp(key: ValueKey('$size-$language-$scale')),
              ),
            );
            tester
                .state<NavigatorState>(find.byType(Navigator))
                .pushNamed('/moderator/queue');
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '$size $language $scale',
            );
            for (final label in ['À qualifier', 'À préciser', 'Affectées']) {
              final finder = find.text(tx(label));
              expect(finder, findsOneWidget);
              Element? materialElement;
              tester.element(finder).visitAncestorElements((element) {
                if (element.widget is Material) {
                  materialElement = element;
                  return false;
                }
                return true;
              });
              final material = materialElement!.widget as Material;
              final materialRect = tester.getRect(
                find.byElementPredicate((e) => e == materialElement),
              );
              final roundedClip = (material.borderRadius ?? BorderRadius.zero)
                  .resolve(
                    language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
                  )
                  .toRRect(materialRect);
              final bounds = tester.getRect(finder).deflate(0.5);
              for (final corner in [
                bounds.topLeft,
                bounds.topRight,
                bounds.bottomLeft,
                bounds.bottomRight,
              ]) {
                expect(
                  roundedClip.contains(corner),
                  isTrue,
                  reason: '$label coupé ($size $language $scale)',
                );
              }
            }
            final nav = tester.getRect(find.byType(MsBottomNav));
            expect(nav.bottom, lessThanOrEqualTo(size.height));
            expect(nav.left, greaterThanOrEqualTo(0));
            expect(nav.right, lessThanOrEqualTo(size.width));
            final scaffold = tester.widget<Scaffold>(
              find.byType(Scaffold).last,
            );
            expect(scaffold.backgroundColor, AppColors.background);
            if (capture &&
                size.width == 532 &&
                (scale == 1.0 || scale == 2.0)) {
              await tester.runAsync(() async {
                final boundary =
                    screenshotKey.currentContext!.findRenderObject()
                        as RenderRepaintBoundary;
                final image = await boundary.toImage();
                final bytes = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                final file = File(
                  'build/moderator-layout/$language-$scale.png',
                );
                await file.parent.create(recursive: true);
                await file.writeAsBytes(bytes!.buffer.asUint8List());
                image.dispose();
              });
            }
          }
        }
      }
    },
  );
}
