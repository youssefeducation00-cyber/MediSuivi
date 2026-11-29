import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/core/device_reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('Patient reminders are scheduled without health details and cancelled on logout', () async {
    final messenger = binding.defaultBinaryMessenger;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final schedules = <Map<Object?, Object?>>[];
    var cancellations = 0;
    messenger.setMockMethodCallHandler(
      const MethodChannel('flutter_timezone'),
      (_) async => 'Africa/Casablanca',
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        switch (call.method) {
          case 'initialize':
          case 'requestNotificationsPermission':
          case 'canScheduleExactNotifications':
            return true;
          case 'cancelAll':
            cancellations++;
          case 'zonedSchedule':
            schedules.add(call.arguments as Map<Object?, Object?>);
        }
        return null;
      },
    );
    SharedPreferences.setMockInitialValues({});
    final store = AppStore.instance;
    store.role = 'patient';
    AuthService.instance.user = {'id': 1, 'role': 'patient'};
    store.data = {
      'language': 'fr',
      'reminders': [
        {'title': 'Mesure privée', 'time': '08:00', 'recurrence': 'daily'},
        {
          'title': 'Médicament privé',
          'time': '18:00',
          'recurrence': 'weekdays',
          'treatmentId': 't1',
        },
        {
          'title': 'Désactivé',
          'time': '20:00',
          'recurrence': 'daily',
          'enabled': false,
        },
      ],
    };

    final reminders = DeviceReminders.instance;
    await reminders.start();
    expect(schedules, isEmpty);
    expect(await reminders.setEnabled(true), isTrue);
    expect(schedules, hasLength(6));
    expect(schedules.map((row) => row['id']).toSet(), hasLength(6));
    expect(
      schedules.every(
        (row) =>
            row['body'] ==
            'Vous avez un rappel. Ouvrez l’application pour le consulter.',
      ),
      isTrue,
    );
    expect(
      schedules.every((row) => row['timeZoneName'] == 'Africa/Casablanca'),
      isTrue,
    );

    final beforeLogout = cancellations;
    store.role = null;
    await reminders.synchronize();
    expect(cancellations, beforeLogout + 1);
    expect(reminders.enabled, isFalse);
  });
}
