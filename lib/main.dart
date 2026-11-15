import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_store.dart';
import 'core/auth_service.dart';
import 'core/widgets/startup_error.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AppStore.instance.load();
    await AuthService.instance.restore();
    await AppStore.instance.enterAccount();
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
