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
import 'package:medsuiviv1/core/medical_workflow.dart';
import 'package:medsuiviv1/features/specs/screen_registry.dart';
import 'package:medsuiviv1/core/widgets/figma_icon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Tous les parcours réels restent utilisables sur mobile FR et AR',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final store = AppStore.instance;
      await store.load();
      final flow = MedicalWorkflow(store);
      // Fixtures exist only in this test; no medical examples are seeded in the app.
      store.role = 'patient';
      final id = await flow.submit('Nouvelles mesures', 'Diabète', [], true);
      store.role = 'moderator';
      await flow.moderate(id, 'affectée', 'doctor-demo');
      store.role = 'doctor';
      store.doctorId = 'doctor-demo';
      await flow.draft(id, 'Réponse de test à relire avant validation.', 'fr');
      await store.add('measures', {
        'disease': 'Diabète',
        'value': 1.08,
        'unit': 'g/L',
        'date': DateTime.now().toIso8601String(),
        'context': 'À jeun',
      });
      final capture = Platform.environment['FIGMA_REVIEW'] == '1';
      final previousShadows = debugDisableShadows;
      debugDisableShadows = !capture;
      addTearDown(() => debugDisableShadows = previousShadows);
      if (capture) {
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
        for (final family in ['Inter', 'NotoSansArabic']) {
          final loader = FontLoader(family)
            ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
          await loader.load();
        }
      }
      for (final language in ['fr', 'ar']) {
        await store.set('language', language);
        for (final spec in ScreenRegistry.all) {
          store.role = spec.route.startsWith('/doctor/')
              ? 'doctor'
              : spec.route.startsWith('/moderator/')
              ? 'moderator'
              : 'patient';
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MediSuiviApp(key: ValueKey('${spec.route}-$language')),
            ),
          );
          final nav = tester.state<NavigatorState>(find.byType(Navigator));
          if (spec.route != '/role') {
            nav.pushNamed(
              spec.route,
              arguments:
                  spec.route.startsWith('/doctor/') ||
                      spec.route.startsWith('/moderator/') ||
                      spec.route == '/patient/request-status' ||
                      spec.route == '/patient/validated-answer'
                  ? id
                  : null,
            );
          }
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '${spec.route} ($language)',
          );
          final home = find.byTooltip(tx('Accueil'));
          if (home.evaluate().length == 1) {
            expect(
              tester.getCenter(home).dx,
              language == 'ar' ? greaterThan(195) : lessThan(195),
              reason: 'Position de l’accueil : ${spec.route} ($language)',
            );
          }
          for (final element in find.byType(FigmaIcon).evaluate()) {
            final icon = element.widget as FigmaIcon;
            final path = figmaAssets[figmaRouteNodes[icon.route]]?[icon.name];
            if (path != null) {
              final svg = File(path).readAsStringSync();
              final width = double.parse(
                RegExp(r'<svg[^>]*width="([\d.]+)"').firstMatch(svg)![1]!,
              );
              final height = double.parse(
                RegExp(r'<svg[^>]*height="([\d.]+)"').firstMatch(svg)![1]!,
              );
              expect(
                element.size,
                Size(width, height),
                reason: '$path on ${spec.route}',
              );
            }
          }
          if (capture) {
            await tester.runAsync(() async {
              final boundary =
                  key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await boundary.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final name = spec.route.replaceAll('/', '_');
              final file = File('build/figma-review/$language$name.png');
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        }
      }
      debugDisableShadows = previousShadows;
    },
  );

  test(
    'Chaque icône Figma référencée existe localement et conserve sa géométrie',
    () {
      for (final map in figmaAssets.values) {
        for (final path in map.values) {
          final text = File(path).readAsStringSync();
          expect(text, contains('<svg'));
          expect(
            RegExp(r'<svg[^>]*width="[\d.]+"').hasMatch(text),
            isTrue,
            reason: path,
          );
          expect(
            RegExp(r'<svg[^>]*height="[\d.]+"').hasMatch(text),
            isTrue,
            reason: path,
          );
        }
      }
    },
  );
}
