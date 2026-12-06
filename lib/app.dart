import 'features/shared/local_ai_screen.dart';
import 'features/shared/privacy_screen.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'core/app_store.dart';
import 'core/app_language.dart';
import 'core/medical_api.dart';
import 'core/widgets/language_button.dart';
import 'features/specs/screen_registry.dart';
import 'features/shared/spec_screen.dart';
import 'features/shared/question_assistant.dart';
import 'features/shared/workflow_screen.dart';
import 'features/shared/doctor_screen.dart';
import 'features/shared/tracking_screen.dart';
import 'features/shared/faq_screen.dart';
import 'features/shared/care_plan_screen.dart';
import 'features/shared/health_summary_screen.dart';
import 'features/shared/patient_dashboard.dart';
import 'features/shared/disease_selection_screen.dart';
import 'features/shared/connected_workflow_screen.dart';
import 'features/shared/connected_faq_screen.dart';

class MediSuiviApp extends StatelessWidget {
  const MediSuiviApp({super.key, this.initialRoute = '/role'});
  final String initialRoute;
  MaterialPageRoute<void> page(
    RouteSettings settings,
    Widget Function(BuildContext) create,
  ) => MaterialPageRoute<void>(
    settings: settings,
    builder: (context) => ListenableBuilder(
      listenable: AppStore.instance,
      builder: (context, _) {
        final route = settings.name ?? '/role';
        final role =
            route.startsWith('/patient/') ||
                AppStore.onboardingRoutes.contains(route)
            ? 'patient'
            : route.startsWith('/doctor/')
            ? 'doctor'
            : route.startsWith('/moderator/')
            ? 'moderator'
            : null;
        if (role != null && AppStore.instance.role != role) {
          return Scaffold(
            appBar: AppBar(
              title: Text(tx('Accès refusé')),
              actions: const [LanguageButton()],
            ),
            body: Center(
              child: TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .pushNamedAndRemoveUntil('/role', (_) => false),
                child: Text(tr('Choisir mon espace', 'اختر فضائي')),
              ),
            ),
          );
        }
        return create(context);
      },
    ),
  );
  Route<void> generate(RouteSettings settings) {
    final route = settings.name ?? '/role';
    final special = {
      '/patient/local-ai',
      '/patient/summary',
      '/patient/diseases',
      '/patient/chat',
      '/patient/tracking',
      '/patient/hypertension',
      '/patient/asthma',
      '/moderator/faq',
      '/doctor/profile',
    };
    if (!special.contains(route) &&
        !ScreenRegistry.all.any((s) => s.route == route)) {
      return page(
        settings,
        (context) => Scaffold(
          appBar: AppBar(
            title: Text(tx('Page introuvable')),
            actions: const [LanguageButton()],
          ),
          body: Center(
            child: TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .pushNamedAndRemoveUntil('/role', (_) => false),
              child: Text(tx('Revenir à l’accueil')),
            ),
          ),
        ),
      );
    }
    if (MedicalApi.connected &&
        (route.startsWith('/doctor/') ||
            (route.startsWith('/moderator/') && route != '/moderator/faq') ||
            [
              '/patient/request-status',
              '/patient/validated-answer',
              '/patient/notifications',
            ].contains(route))) {
      return page(
        settings,
        (_) => ConnectedWorkflowScreen(
          route: route,
          questionId: settings.arguments is String
              ? settings.arguments as String
              : null,
        ),
      );
    }
    if (route == '/patient/local-ai') {
      return page(settings, (_) => const LocalAiScreen());
    }
    if (route == '/patient/privacy') {
      return page(settings, (_) => const PrivacyScreen());
    }
    if (route == '/diseases' || route == '/patient/diseases') {
      return page(
        settings,
        (_) => DiseaseSelectionScreen(onboarding: route == '/diseases'),
      );
    }
    if (route == '/patient/home' || route == '/patient/ar-home') {
      return page(settings, (_) => const PatientDashboard());
    }
    if (route == '/patient/summary') {
      return page(settings, (_) => const HealthSummaryScreen());
    }
    if (MedicalApi.connected &&
        ['/patient/faq', '/moderator/faq'].contains(route)) {
      return page(settings, (_) => ConnectedFaqScreen(route: route));
    }
    if (route == '/patient/faq' || route == '/moderator/faq') {
      return page(settings, (_) => const FaqScreen());
    }
    if (route == '/patient/reminders' || route == '/patient/treatments') {
      return page(
        settings,
        (_) => CarePlanScreen(reminders: route == '/patient/reminders'),
      );
    }
    if (route.startsWith('/doctor/')) {
      return page(
        settings,
        (_) => DoctorScreen(
          route: route,
          questionId: settings.arguments is String
              ? settings.arguments as String
              : null,
        ),
      );
    }
    if (route.startsWith('/moderator/') ||
        [
          '/patient/request-status',
          '/patient/validated-answer',
        ].contains(route)) {
      return page(
        settings,
        (_) => WorkflowScreen(
          route: route,
          questionId: settings.arguments is String
              ? settings.arguments as String
              : null,
        ),
      );
    }
    if ([
      '/patient/tracking',
      '/patient/diabetes',
      '/patient/hypertension',
      '/patient/asthma',
      '/patient/add-measure',
      '/patient/history',
    ].contains(route)) {
      return page(
        settings,
        (_) => TrackingScreen(
          route: route,
          initialDisease:
              ['Diabète', 'Hypertension', 'Asthme'].contains(settings.arguments)
              ? settings.arguments as String
              : route.contains('hypertension')
              ? 'Hypertension'
              : route.contains('asthma')
              ? 'Asthme'
              : 'Diabète',
        ),
      );
    }
    if (route == '/patient/chat' || route == '/patient/ask') {
      return page(settings, (_) => const ChatScreen());
    }
    // Legacy Arabic-home URL uses the same real data as the normal home.
    return page(
      settings,
      (_) => SpecScreen(
        spec: ScreenRegistry.byRoute(
          route == '/patient/ar-home' ? '/patient/home' : route,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppStore.instance,
    builder: (context, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MediSuivi',
      theme: AppTheme.light,
      locale: Locale(isArabic ? 'ar' : 'fr'),
      supportedLocales: const [Locale('fr'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      initialRoute: initialRoute,
      onGenerateRoute: generate,
    ),
  );
}
