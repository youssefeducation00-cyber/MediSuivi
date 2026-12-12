import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_store.dart';
import 'core/auth_service.dart';
import 'core/device_reminders.dart';
import 'core/widgets/startup_error.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AuthService.configureLocalAndroid();
    await AppStore.instance.load();
    await AuthService.instance.restore();
    await AppStore.instance.enterAccount();
    try {
      await DeviceReminders.instance.start();
    } catch (_) {
      // Device scheduling is optional and does not block account access.
    }
    runApp(
      MediSuiviApp(
        initialRoute: switch (AppStore.instance.role) {
          'patient' => AppStore.instance.patientStartRoute,
          'doctor' => '/doctor/requests',
          'moderator' => '/moderator/queue',
          _ => '/role',
        },
      ),
    );
  } catch (_) {
    runApp(StartupErrorApp(retry: main));
  }
}
