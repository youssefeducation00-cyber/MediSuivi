import 'screen_spec.dart';
import 'onboarding_specs.dart';
import 'patient_specs.dart';
import 'moderator_specs.dart';
import 'doctor_specs.dart';
import 'state_specs.dart';

abstract final class ScreenRegistry {
  static final List<ScreenSpec> all = [
    ...onboardingSpecs,
    ...patientSpecs,
    ...moderatorSpecs,
    ...doctorSpecs,
    ...stateSpecs,
  ];

  static ScreenSpec byRoute(String route) {
    return all.firstWhere(
      (screen) => screen.route == route,
      orElse: () => all.first,
    );
  }
}
