import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/medical_workflow.dart';
import 'package:medsuiviv1/core/care_plan.dart';
import 'package:medsuiviv1/features/specs/screen_registry.dart';
import 'package:medsuiviv1/core/widgets/startup_error.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  late String pendingId, answeredId;
  setUpAll(() async {
    for (final entry in {
      'Inter': 'assets/fonts/Inter.ttf',
      'NotoSansArabic': 'assets/fonts/NotoSansArabic.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    final flow = MedicalWorkflow(store);
    store.role = 'patient';
    // Exercise every disease layout; real accounts have no default diagnoses.
    await store.savePatientDiseases(AppStore.supportedDiseases.toSet());
    pendingId = await flow.submit(
      'Question de démonstration',
      'Diabète',
      [],
      true,
    );
    answeredId = await flow.submit(
      'Question avec réponse validée',
      'Diabète',
      [],
      true,
    );
    store.role = 'moderator';
    await flow.moderate(pendingId, 'affectée', 'doctor-demo');
    await flow.moderate(answeredId, 'affectée', 'doctor-demo');
    store.role = 'doctor';
    store.doctorId = 'doctor-demo';
    await flow.draft(pendingId, 'Brouillon de démonstration à relire.', 'fr');
    await flow.draft(answeredId, 'Réponse de démonstration validée.', 'fr');
    final answer = flow.getRequest(answeredId);
    await flow.validate(
      answeredId,
      answer['revision'] as int,
      answer['draft'] as String,
    );
    await flow.publishFaq(
      'Question générale de démonstration',
      'Réponse générale de démonstration.',
      'Diabète',
      'fr',
      true,
    );
    store.role = 'patient';
    final plan = CarePlan(store);
    await plan.saveTreatment(
      name: 'Traitement de démonstration',
      dosage: 'Selon ordonnance',
      active: true,
    );
    await plan.saveReminder(
      title: 'Rappel de démonstration',
      time: '08:00',
      recurrence: 'daily',
      enabled: true,
      treatmentId: store.list('treatments').single['id'] as String,
    );
  });
  final routes = {
    ...ScreenRegistry.all.map((s) => s.route),
    '/patient/chat',
    '/patient/tracking',
    '/patient/hypertension',
    '/patient/asthma',
    '/doctor/profile',
    '/moderator/faq',
  };
  for (final width in [320.0, 390.0, 532.0]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      for (final language in ['fr', 'ar']) {
        testWidgets('Boutons : largeur $width, texte $scale, langue $language', (
          tester,
        ) async {
          final previousErrorHandler = FlutterError.onError;
          FlutterError.onError = (details) {
            if (details.exception.toString().contains('overflow')) {
              debugPrint(details.toString());
            }
            previousErrorHandler?.call(details);
          };
          addTearDown(() => FlutterError.onError = previousErrorHandler);
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await store.set('language', language);
          for (final route in routes) {
            store.role = route.startsWith('/doctor/')
                ? 'doctor'
                : route.startsWith('/moderator/')
                ? 'moderator'
                : 'patient';
            await tester.pumpWidget(
              MediSuiviApp(key: ValueKey('$route-$width-$scale-$language')),
            );
            if (route != '/role') {
              tester
                  .state<NavigatorState>(find.byType(Navigator))
                  .pushNamed(
                    route,
                    arguments: route == '/patient/validated-answer'
                        ? answeredId
                        : route.startsWith('/doctor/') ||
                              route.startsWith('/moderator/') ||
                              route == '/patient/request-status'
                        ? pendingId
                        : null,
                  );
            }
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '$route ($width, $scale, $language)',
            );
            for (final element in find.byType(IconButton).evaluate()) {
              final button = element.widget as IconButton;
              expect(
                button.tooltip,
                isNotNull,
                reason: 'Icône sans libellé accessible : $route',
              );
            }
            for (final element
                in find
                    .byWidgetPredicate((w) => w is ButtonStyleButton)
                    .evaluate()) {
              for (final label
                  in find
                      .descendant(
                        of: find.byWidget(element.widget),
                        matching: find.byType(RichText),
                      )
                      .evaluate()) {
                final paragraph = label.findRenderObject();
                if (paragraph is RenderParagraph) {
                  expect(
                    paragraph.didExceedMaxLines,
                    isFalse,
                    reason:
                        'Libellé tronqué : $route ($width, $scale, $language)',
                  );
                }
              }
            }
            for (
              var i = 0;
              i < find.byType(ExpansionTile).evaluate().length;
              i++
            ) {
              final tile = tester.widget<ExpansionTile>(
                find.byType(ExpansionTile).at(i),
              );
              final title = find.byWidget(tile.title);
              await tester.ensureVisible(title);
              await tester.pumpAndSettle();
              await tester.tap(title);
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: 'Section ouverte : $route ($width, $scale, $language)',
              );
            }
            for (
              var i = 0;
              i < find.byType(DropdownButton<String>).evaluate().length;
              i++
            ) {
              final dropdown = find.byType(DropdownButton<String>).at(i);
              await tester.ensureVisible(dropdown);
              await tester.pumpAndSettle();
              await tester.tap(dropdown);
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: 'Menu ouvert : $route ($width, $scale, $language)',
              );
              tester.state<NavigatorState>(find.byType(Navigator)).pop();
              await tester.pumpAndSettle();
            }
            if (route == '/patient/add-measure') {
              final date = find.byType(TextField).at(1);
              await tester.ensureVisible(date);
              await tester.pumpAndSettle();
              await tester.tap(date);
              await tester.pumpAndSettle();
              expect(find.byType(DatePickerDialog), findsOneWidget);
              expect(
                tester.takeException(),
                isNull,
                reason: 'Calendrier $width $scale $language',
              );
              final ok = MaterialLocalizations.of(
                tester.element(find.byType(DatePickerDialog)),
              ).okButtonLabel;
              await tester.tap(find.text(ok));
              await tester.pumpAndSettle();
              expect(find.byType(TimePickerDialog), findsOneWidget);
              expect(
                tester.takeException(),
                isNull,
                reason: 'Heure mesure $width $scale $language',
              );
              tester.state<NavigatorState>(find.byType(Navigator)).pop();
              await tester.pumpAndSettle();
            }
          }
        });
      }
    }
  }
  for (final language in ['fr', 'ar']) {
    testWidgets(
      'Boutons des dialogues et erreur de démarrage : $language, petit écran, texte agrandi',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        tester.platformDispatcher.localeTestValue = Locale(language);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearLocaleTestValue);
        await store.set('language', language);
        for (final route in ['/patient/reminders', '/patient/treatments']) {
          await tester.pumpWidget(
            MediSuiviApp(key: ValueKey('$route-$language-dialog')),
          );
          tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byTooltip(language == 'ar' ? 'تعديل' : 'Modifier'),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byTooltip(language == 'ar' ? 'تعديل' : 'Modifier'),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Dialogue $route $language',
          );
          if (route == '/patient/reminders') {
            for (
              var i = 0;
              i < find.byType(DropdownButton<String>).evaluate().length;
              i++
            ) {
              final dropdown = find.byType(DropdownButton<String>).at(i);
              await tester.ensureVisible(dropdown);
              await tester.pumpAndSettle();
              await tester.tap(dropdown);
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: 'Sélecteur du rappel $language',
              );
              tester.state<NavigatorState>(find.byType(Navigator)).pop();
              await tester.pumpAndSettle();
            }
            final time = find.byType(TextFormField).at(1);
            await tester.ensureVisible(time);
            await tester.pumpAndSettle();
            await tester.tap(time);
            await tester.pumpAndSettle();
            expect(find.byType(TimePickerDialog), findsOneWidget);
            expect(
              tester.takeException(),
              isNull,
              reason: 'Sélecteur horaire $language',
            );
            tester.state<NavigatorState>(find.byType(Navigator)).pop();
            await tester.pumpAndSettle();
          }
          final buttons = find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextButton),
          );
          for (final element in buttons.evaluate()) {
            await tester.ensureVisible(find.byWidget(element.widget));
            await tester.pumpAndSettle();
            expect(
              tester.getRect(find.byWidget(element.widget)).width,
              greaterThan(0),
            );
          }
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(
          StartupErrorApp(key: ValueKey(language), retry: () async {}),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Erreur de démarrage $language',
        );
      },
    );
  }
}
