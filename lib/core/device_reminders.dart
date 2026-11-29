import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app_store.dart';
import 'auth_service.dart';
import 'care_plan.dart';

class DeviceReminders extends ChangeNotifier with WidgetsBindingObserver {
  DeviceReminders._();
  static final instance = DeviceReminders._();
  final _plugin = FlutterLocalNotificationsPlugin();
  final _store = AppStore.instance;
  Future<void> _queue = Future.value();
  SharedPreferences? _prefs;
  String? _signature;
  bool _started = false;
  bool failed = false;

  bool get supported =>
      !kIsWeb &&
      [
        TargetPlatform.android,
        TargetPlatform.iOS,
      ].contains(defaultTargetPlatform);
  String? get _preference {
    if (_store.role != 'patient') return null;
    final auth = AuthService.instance;
    final account = auth.user?['id'];
    if (account == null && !AuthService.demoMode) return null;
    return 'device-reminders:${Uri.encodeComponent(auth.baseUrl)}:${account ?? 'demo'}';
  }

  bool get enabled => _prefs?.getBool(_preference ?? '') == true;

  Future<void> start() async {
    if (!supported || _started) return;
    _prefs = await SharedPreferences.getInstance();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_reminder'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    tzdata.initializeTimeZones();
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_refresh);
    await synchronize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() => unawaited(synchronize());

  Future<bool> setEnabled(bool value) async {
    final key = _preference;
    if (!_started || key == null) return false;
    if (value) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final granted = android != null
          ? await android.requestNotificationsPermission()
          : await ios?.requestPermissions(alert: true, sound: true);
      if (granted != true || key != _preference) return false;
      if (android != null &&
          await android.canScheduleExactNotifications() == false) {
        await android.requestExactAlarmsPermission();
      }
      if (key != _preference) return false;
    }
    await _prefs!.setBool(key, value);
    await synchronize();
    notifyListeners();
    return !failed;
  }

  Future<void> synchronize() {
    if (!_started) return Future.value();
    return _queue = _queue.then((_) async {
      try {
        await _sync();
        if (failed) {
          failed = false;
          notifyListeners();
        }
      } catch (_) {
        _signature = null;
        failed = true;
        notifyListeners();
      }
    });
  }

  Future<void> _sync() async {
    if (!enabled) {
      if (_signature != 'off') await _plugin.cancelAll();
      _signature = 'off';
      return;
    }
    final location = tz.getLocation(
      (await FlutterTimezone.getLocalTimezone()).identifier,
    );
    final now = tz.TZDateTime.now(location);
    final arabic = _store.data['language'] == 'ar';
    final plan = CarePlan(_store);
    final rows = _store
        .list('reminders')
        .where((row) => row['enabled'] != false && plan.configured(row))
        .toList();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final exact = await android?.canScheduleExactNotifications() == true;
    final signature = jsonEncode([
      _preference,
      location.name,
      now.toIso8601String().substring(0, 10),
      arabic,
      exact,
      rows,
    ]);
    if (signature == _signature) return;
    await _plugin.cancelAll();
    final schedules = <({tz.TZDateTime date, DateTimeComponents? repeat})>[];
    for (final row in rows) {
      final clock = (row['time'] as String).split(':').map(int.parse).toList();
      final recurrence = row['recurrence'];
      final today = now.toIso8601String().substring(0, 10);
      if (recurrence == 'once') {
        final created = DateTime.tryParse(
          (row['scheduleDate'] ?? row['date'] ?? '').toString(),
        );
        if (created == null || row['completedDate'] != null) continue;
        final start = tz.TZDateTime.from(created, location);
        var date = tz.TZDateTime(
          location,
          start.year,
          start.month,
          start.day,
          clock[0],
          clock[1],
        );
        if (!date.isAfter(start)) {
          date = tz.TZDateTime(
            location,
            start.year,
            start.month,
            start.day + 1,
            clock[0],
            clock[1],
          );
        }
        if (date.isAfter(now)) schedules.add((date: date, repeat: null));
        continue;
      }
      final weekdays = recurrence == 'weekdays';
      final seen = <int>{};
      for (var offset = 0; offset <= 7; offset++) {
        final date = tz.TZDateTime(
          location,
          now.year,
          now.month,
          now.day + offset,
          clock[0],
          clock[1],
        );
        if (!date.isAfter(now) ||
            (offset == 0 && row['completedDate'] == today)) {
          continue;
        }
        if (weekdays &&
            (date.weekday > DateTime.friday || !seen.add(date.weekday))) {
          continue;
        }
        schedules.add((
          date: date,
          repeat: weekdays
              ? DateTimeComponents.dayOfWeekAndTime
              : DateTimeComponents.time,
        ));
        if (!weekdays) break;
      }
    }
    schedules.sort((a, b) => a.date.compareTo(b.date));
    final limit = defaultTargetPlatform == TargetPlatform.iOS
        ? 64
        : schedules.length;
    for (final (index, schedule) in schedules.take(limit).indexed) {
      await _plugin.zonedSchedule(
        id: index,
        title: 'MediSuivi',
        body: arabic
            ? 'لديك تذكير. افتح التطبيق للاطلاع عليه.'
            : 'Vous avez un rappel. Ouvrez l’application pour le consulter.',
        scheduledDate: schedule.date,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'care_reminders',
            arabic ? 'التذكيرات' : 'Rappels',
            visibility: NotificationVisibility.private,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: schedule.repeat,
      );
    }
    _signature = signature;
  }
}
