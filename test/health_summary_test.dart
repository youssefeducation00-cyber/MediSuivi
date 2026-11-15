import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/health_summary.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.role = 'patient';
  });

  test('Calendar window includes first midnight and excludes future and invalid dates', () {
    store.data = {
      'measures': [
        {'date': '2026-11-05T00:00:00'},
        {'date': '2026-11-11T10:00:00'},
        {'date': '2026-11-11T11:00:00'},
        {'date': '2026-11-04T23:59:59'},
        {'date': '2026-11-11T12:01:00'},
        {'date': 'invalid'},
      ],
    };
    final summary = HealthSummary(store, now: DateTime(2026, 11, 11, 12));
    expect(summary.measures.length, 3);
    expect(summary.recordedDays, 2);
    expect(summary.measures.first['date'], '2026-11-11T11:00:00');
  });

  test(
    'Weekend, disabled, unconfigured and completed reminders are excluded',
    () {
      store.data = {
        'reminders': [
          {'time': '09:00', 'recurrence': 'daily'},
          {'time': '08:00', 'recurrence': 'once'},
          {'time': '07:00', 'recurrence': 'weekdays'},
          {'time': '06:00', 'recurrence': 'daily', 'enabled': false},
          {
            'time': '05:00',
            'recurrence': 'daily',
            'completedDate': '2026-11-14',
          },
          {'time': '99:00', 'recurrence': 'daily'},
        ],
      };
      final summary = HealthSummary(store, now: DateTime(2026, 11, 14));
      expect(summary.pendingReminders.map((r) => r['time']), [
        '08:00',
        '09:00',
      ]);
    },
  );

  test('Only explicit events in the period are counted', () {
    store.data = {
      'reminders': [
        {
          'history': [
            {'at': '2026-11-05T00:00:00', 'status': 'taken'},
            {'at': '2026-11-11T10:00:00', 'status': 'skipped'},
            {'at': '2026-11-04T23:59:59', 'status': 'taken'},
            {'at': '2026-11-12T00:00:00', 'status': 'taken'},
            {'at': 'invalid', 'status': 'taken'},
            'invalid',
          ],
        },
      ],
    };
    final summary = HealthSummary(store, now: DateTime(2026, 11, 11, 12));
    expect(summary.events('taken'), 1);
    expect(summary.events('skipped'), 1);
  });

  for (final language in ['fr', 'ar']) {
    testWidgets('Summary mobile layout and period switch $language', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      store.data = {'language': language};
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient/summary'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNWidgets(3));
      await tester.tap(find.byType(ChoiceChip).at(1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SelectableText), findsOneWidget);
    });
  }

  testWidgets('Summary rejects another role', (tester) async {
    store.role = 'doctor';
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient/summary'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNothing);
    expect(find.text('Accès refusé'), findsOneWidget);
  });
}
