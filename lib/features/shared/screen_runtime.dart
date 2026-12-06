import '../../core/patient_dossier.dart';
import '../../core/search_text.dart';
import '../../core/widgets/ms_search_field.dart';
import '../../core/privacy_notice.dart';
import '../../core/dossier_declarations.dart';
import '../../core/app_language.dart';
import 'family_history_dialog.dart';
import 'medical_history_dialog.dart';
import 'care_plan_screen.dart';
import 'prescription_camera.dart';
import 'photo_ocr_dialog.dart';

import 'dart:convert';
import 'dart:typed_data';

import '../../core/ar_catalog.dart';

import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/app_store.dart';
import '../../core/auth_service.dart';
import '../../core/care_plan.dart';
import '../../core/measurement_format.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/theme/app_colors.dart';
import '../specs/screen_spec.dart';

class ScreenRuntime extends StatefulWidget {
  const ScreenRuntime({super.key, required this.spec, required this.builder});
  final ScreenSpec spec;
  final Widget Function(BuildContext, ScreenRuntimeState) builder;
  @override
  State<ScreenRuntime> createState() => ScreenRuntimeState();
}

class ScreenRuntimeState extends State<ScreenRuntime> {
  final fields = <int, TextEditingController>{};
  final choices = <int, String>{};
  final store = AppStore.instance;
  String get route => widget.spec.route;
  String? pickedName;
  bool trackingDiseaseVisible(String disease) {
    return store.patientDiseases.contains(disease);
  }

  int? resetChallenge;
  bool saving = false;
  bool optionalExpanded = false;
  final otherDiabetesAnchor = GlobalKey();
  final otherDiabetesFocus = FocusNode();
  bool privacyAccepted = false;
  static const optionalFields = ['Groupe sanguin'];
  AuthFailure? authError;
  final errorAnchor = GlobalKey();
  final visiblePasswords = <int>{};
  @override
  void initState() {
    super.initState();
    var saved = store.data['form:$route'] as Map? ?? {};
    if (route == '/tracking-settings' &&
        saved.isNotEmpty &&
        saved['_schema'] != 2) {
      final legacy = saved;
      saved = <String, dynamic>{};
      for (var i = 0; i < widget.spec.blocks.length; i++) {
        switch (widget.spec.blocks[i].title) {
          case 'Diabète · Type de diabète':
            saved['choice:$i'] = legacy['choice:1'];
          case 'Précisez le type de diabète':
            saved['$i'] = legacy['2'];
          case 'Diabète · Année du diagnostic':
            saved['$i'] = legacy['3'];
          case 'Hypertension · Rappels de mesure':
            saved['choice:$i'] = legacy['choice:4'];
          case 'Hypertension · Année du diagnostic':
            saved['$i'] = legacy['5'];
        }
      }
    }
    for (var i = 0; i < widget.spec.blocks.length; i++) {
      final b = widget.spec.blocks[i];
      if (b.kind == BlockKind.field) {
        fields[i] = TextEditingController(
          text:
              b.obscure ||
                  (!AuthService.demoMode &&
                      const [
                        '/patient-login',
                        '/patient-signup',
                        '/verify-account',
                        '/pro-login',
                        '/doctor-access-request',
                        '/moderator-2fa',
                        '/password-reset',
                      ].contains(route))
              ? ''
              : saved['$i'] as String? ??
                    (route == '/patient/add-measure'
                        ? (b.title == 'Date et heure'
                              ? DateTime.now().toIso8601String().substring(
                                  0,
                                  16,
                                )
                              : '')
                        : route == '/moderator-2fa'
                        ? ''
                        : tx(b.value)),
        );
        if (AuthService.demoMode && !b.obscure) {
          final profileKey = route == '/pro-login'
              ? 'demoProfessionalProfile'
              : 'demoUserProfile';
          final profile = store.data[profileKey] as Map? ?? {};
          if (const [
                '/patient-login',
                '/patient-signup',
                '/patient/profile',
                '/pro-login',
              ].contains(route) &&
              profile[b.title] is String) {
            fields[i]!.text = profile[b.title] as String;
          }
        }
        if (!AuthService.demoMode &&
            ['/general-info', '/patient/profile'].contains(route)) {
          final profile = store.data['patientProfile'] as Map? ?? {};
          if (b.title == 'E-mail') {
            fields[i]!.text =
                AuthService.instance.user?['email']?.toString() ?? '';
          } else if (profile[b.title] is String) {
            fields[i]!.text = profile[b.title] as String;
          }
        }
      }
      if (b.kind == BlockKind.pills && b.items.isNotEmpty) {
        final previous = saved['choice:$i'] as String?;
        if (previous != null ||
            AuthService.demoMode ||
            route != '/tracking-settings') {
          choices[i] = previous ?? b.items.first.title;
        }
      }
      if (route == '/tracking-settings' && b.title != null) {
        final parts = b.title!.split(' · ');
        if (parts.length == 2) {
          final details = store.data['trackingDetails'] as Map? ?? {};
          final savedDisease = details[parts.first] as Map? ?? {};
          final previous = savedDisease[parts.last];
          if (previous is String) {
            if (fields.containsKey(i)) fields[i]!.text = previous;
            if (b.kind == BlockKind.pills &&
                b.items.any((item) => item.title == previous)) {
              choices[i] = previous;
            }
          }
        } else if (b.title == 'Précisez le type de diabète') {
          final details = store.data['trackingDetails'] as Map? ?? {};
          final diabetes = details['Diabète'] as Map? ?? {};
          if (diabetes['Type précisé'] is String) {
            fields[i]!.text = diabetes['Type précisé'] as String;
          }
        }
      }
    }
    store.addListener(refresh);
  }

  void refresh() {
    final saved = store.data['form:$route'] as Map? ?? {};
    for (final e in fields.entries) {
      final initial = widget.spec.blocks[e.key].value;
      if (initial != null &&
          !saved.containsKey('${e.key}') &&
          (e.value.text == initial || e.value.text == arabicText(initial))) {
        e.value.text = tx(initial);
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    store.removeListener(refresh);
    for (final f in fields.values) {
      f.dispose();
    }
    otherDiabetesFocus.dispose();
    super.dispose();
  }

  String value(String title) {
    for (final entry in fields.entries) {
      if (widget.spec.blocks[entry.key].title == title) {
        return entry.value.text.trim();
      }
    }
    return '';
  }

  String choice(String title) {
    for (final e in choices.entries) {
      if (widget.spec.blocks[e.key].title == title) return e.value;
    }
    return '';
  }

  String get password =>
      fields.entries
          .where((e) => widget.spec.blocks[e.key].obscure)
          .map((e) => e.value.text)
          .firstOrNull ??
      '';

  void authNavigate(String target) {
    if (mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil(target, (_) => false);
    }
  }

  Future<bool> authenticateAction(SpecAction action) async {
    if (AuthService.demoMode) {
      if ((route == '/patient-login' && action.route == '/patient/home') ||
          (route == '/patient-signup' && action.route == '/verify-account') ||
          (route == '/patient/profile' && action.route == '/patient/home') ||
          (route == '/pro-login' &&
              const [
                '/doctor/requests',
                '/moderator-2fa',
              ].contains(action.route))) {
        final key = route == '/pro-login'
            ? 'demoProfessionalProfile'
            : 'demoUserProfile';
        await store.set(key, {
          ...?store.data[key] as Map?,
          for (final entry in fields.entries)
            if (!widget.spec.blocks[entry.key].obscure)
              widget.spec.blocks[entry.key].title: entry.value.text.trim(),
        });
        if (!mounted) return true;
      }
      String? target;
      if (route == '/patient-login' && action.route == '/patient/home') {
        store.role = 'patient';
        target = '/patient/home';
      } else if (route == '/patient-signup' &&
          action.route == '/verify-account') {
        store.role = 'patient';
        target = '/diseases';
      } else if (route == '/pro-login' && action.route == '/moderator-2fa') {
        store.role = 'moderator';
        target = '/moderator/queue';
      } else if (route == '/doctor-access-request' &&
          action.route == '/professional-verification') {
        store.role = 'doctor';
        target = '/doctor/requests';
      }
      if (target != null) {
        authNavigate(target);
        return true;
      }
      return false;
    }
    final auth = AuthService.instance;
    if (['/patient-login', '/pro-login'].contains(route) &&
        action.label == 'Vérifier mon email') {
      auth.challengeEmail = value('E-mail');
      auth.professionalSignup = route == '/pro-login';
      await auth.resend();
      if (mounted) Navigator.of(context).pushNamed('/verify-account');
      return true;
    }
    if (['/patient-login', '/pro-login'].contains(route) &&
        [
          '/patient/home',
          '/doctor/requests',
          '/moderator-2fa',
        ].contains(action.route)) {
      final email = value('E-mail');
      if (!email.contains('@') || password.isEmpty) {
        throw const AuthFailure(
          'Renseignez votre email et votre mot de passe.',
          'أدخل بريدك الإلكتروني وكلمة المرور.',
        );
      }
      final complete = await auth.login(
        email,
        password,
        professional: route == '/pro-login',
      );
      if (!mounted) return true;
      if (!complete) {
        Navigator.of(context).pushNamed('/moderator-2fa');
        return true;
      }
      await store.enterAccount();
      authNavigate(switch (store.role) {
        'doctor' => '/doctor/requests',
        'moderator' => '/moderator/queue',
        _ => store.patientStartRoute,
      });
      return true;
    }
    if ((route == '/patient-signup' && action.route == '/verify-account') ||
        (route == '/doctor-access-request' &&
            action.route == '/professional-verification')) {
      final professional = route == '/doctor-access-request';
      final email = value('E-mail');
      if (!email.contains('@') || password.isEmpty) {
        throw const AuthFailure(
          'Renseignez un email valide et un mot de passe.',
          'أدخل بريداً إلكترونياً صالحاً وكلمة مرور.',
        );
      }
      if (!professional && password != value('Confirmer le mot de passe')) {
        throw const AuthFailure(
          'Les mots de passe ne correspondent pas.',
          'كلمتا المرور غير متطابقتين.',
        );
      }
      final names = value('Nom complet').split(RegExp(r'\s+'));
      await auth.register({
        'email': email.toLowerCase(),
        'password': password,
        'language': isArabic ? 'ar' : 'fr',
        if (!professional) ...{
          'privacy_notice_accepted': privacyAccepted,
          'privacy_notice_version': privacyNoticeVersion,
        },
        if (professional) ...{
          'first_name': names.first,
          'last_name': names.skip(1).join(' '),
          'specialty': value('Spécialité'),
          'professional_number': value('Numéro professionnel'),
        },
      }, professional: professional);
      if (mounted) Navigator.of(context).pushNamed('/verify-account');
      return true;
    }
    if (route == '/verify-account' && action.route == '/diseases') {
      final professional = auth.professionalSignup;
      await auth.verify(value('Code de vérification'));
      if (!mounted) return true;
      if (!professional) {
        try {
          if (await auth.completeSignupLogin()) {
            await store.enterAccount();
            await store.set('onboardingRoute', '/diseases');
            authNavigate('/diseases');
            return true;
          }
        } on AuthFailure {
          // The code was consumed successfully: continue through login rather
          // than asking the user to verify the same code again.
        }
      }
      message(
        tr(
          professional
              ? 'Email vérifié. Un administrateur doit encore activer votre accès professionnel.'
              : 'Compte vérifié. Vous pouvez vous connecter.',
          professional
              ? 'تم تأكيد البريد. يجب أن يفعّل المسؤول حسابك المهني.'
              : 'تم تأكيد الحساب. يمكنك تسجيل الدخول.',
        ),
      );
      authNavigate(
        professional ? '/professional-verification' : '/patient-login',
      );
      return true;
    }
    if (route == '/verify-account' && action.label == 'Renvoyer le code') {
      await auth.resend();
      if (mounted) {
        message(tr('Un nouveau code a été demandé.', 'تم طلب رمز جديد.'));
      }
      return true;
    }
    if (route == '/moderator-2fa' && action.route == '/moderator/queue') {
      await auth.verify(value('Code de sécurité'), mfa: true);
      await store.enterAccount();
      authNavigate('/moderator/queue');
      return true;
    }
    if (route == '/password-reset' && action.label == 'Envoyer le code') {
      final result = await auth.request(
        'password-reset',
        body: {'email': value('E-mail')},
      );
      resetChallenge = result['challenge_id'] as int?;
      if (mounted) {
        message(
          tr(
            'Si le compte existe, un code sera envoyé.',
            'إذا كان الحساب موجوداً فسيتم إرسال رمز.',
          ),
        );
      }
      return true;
    }
    if (route == '/password-reset' &&
        action.label == 'Modifier le mot de passe') {
      if (resetChallenge == null) {
        throw const AuthFailure(
          'Demandez un code avant de continuer.',
          'اطلب رمزاً قبل المتابعة.',
        );
      }
      await auth.request(
        'password-reset/confirm',
        body: {
          'challenge_id': resetChallenge,
          'code': AuthService.verificationCode(value('Code de vérification')),
          'password': password,
        },
      );
      if (!mounted) return true;
      message(
        tr(
          'Mot de passe modifié. Reconnectez-vous.',
          'تم تغيير كلمة المرور. سجل الدخول من جديد.',
        ),
      );
      authNavigate('/role');
      return true;
    }
    if (route == '/ready' && action.route == '/patient/home') {
      if (auth.role != 'patient') {
        authNavigate('/patient-login');
        return true;
      }
    }
    return false;
  }

  void message(String text) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tx(text))));
  Future<void> saveForm() => store.set('form:$route', {
    if (route == '/tracking-settings') '_schema': 2,
    for (final e in fields.entries)
      if (!widget.spec.blocks[e.key].obscure &&
          !route.contains('login') &&
          !route.contains('signup') &&
          !route.contains('verify') &&
          !route.contains('2fa') &&
          !route.contains('password-reset') &&
          route != '/doctor-access-request')
        '${e.key}': e.value.text,
    for (final e in choices.entries) 'choice:${e.key}': e.value,
  });
  Future<void> act(SpecAction action) async {
    if (saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      saving = true;
      authError = null;
    });
    try {
      final validatesFields =
          !AuthService.demoMode &&
          ((route == '/patient-signup' && action.route == '/verify-account') ||
              (route == '/doctor-access-request' &&
                  action.route == '/professional-verification') ||
              (route == '/general-info' &&
                  action.route == '/history-allergies'));
      if (validatesFields) {
        final missing = fields.entries.where(
          (e) =>
              requiredField(widget.spec.blocks[e.key].title) &&
              e.value.text.trim().isEmpty,
        );
        if (missing.isNotEmpty) {
          throw AuthFailure(
            'Remplissez les champs obligatoires : ${missing.map((e) => tx(widget.spec.blocks[e.key].title!)).join(', ')}.',
            'يرجى ملء جميع الحقول الإلزامية المشار إليها بنجمة.',
          );
        }
      }
      if (route == '/history-allergies' &&
          action.route == '/treatments-setup') {
        final missing = dossierDeclarations.entries.where(
          (entry) =>
              entry.key.startsWith('record:') &&
              store.list(entry.key).isEmpty &&
              store.data[entry.value.key] != true,
        );
        if (missing.isNotEmpty) {
          throw AuthFailure(
            'Renseignez chaque rubrique ou cochez son absence : ${missing.map((e) => e.key.substring(7)).join(', ')}.',
            'أكمل كل قسم أو حدد عدم وجود معلومات فيه.',
          );
        }
      }
      if (route == '/treatments-setup' &&
          action.route == '/tracking-settings' &&
          store.list('treatments').isEmpty &&
          store.data['noCurrentTreatments'] != true) {
        throw const AuthFailure(
          'Ajoutez un traitement ou cochez « Aucun traitement en cours ».',
          'أضف علاجاً أو حدد عدم وجود علاج حالي.',
        );
      }
      if (route == '/patient-signup' &&
          action.route == '/verify-account' &&
          !privacyAccepted) {
        throw const AuthFailure(
          'Lisez la notice « En connaître plus » et cochez votre accord avant de continuer.',
          'اقرأ إشعار «معرفة المزيد» وحدد موافقتك قبل المتابعة.',
        );
      }
      if (await authenticateAction(action)) return;
      if (route == '/tracking-settings' &&
          action.route != null &&
          trackingDiseaseVisible('Diabète') &&
          choice('Diabète · Type de diabète') == 'Autre' &&
          value('Précisez le type de diabète').isEmpty) {
        throw const AuthFailure(
          'Précisez le type de diabète sélectionné.',
          'يرجى تحديد نوع السكري المختار.',
        );
      }
      if (route == '/tracking-settings' && action.route != null) {
        for (final entry in fields.entries) {
          final label = widget.spec.blocks[entry.key].title ?? '';
          if (!label.endsWith('Année du diagnostic') ||
              !trackingDiseaseVisible(label.split(' · ').first)) {
            continue;
          }
          final text = entry.value.text.trim();
          final year = int.tryParse(text);
          if (text.isNotEmpty &&
              (!RegExp(r'^\d{4}$').hasMatch(text) ||
                  year == null ||
                  year < 1900 ||
                  year > DateTime.now().year)) {
            throw AuthFailure(
              '$label : saisissez une année valide, sans année future.',
              'أدخل سنة تشخيص صحيحة دون سنة مستقبلية.',
            );
          }
        }
        await store.set('trackingDetails', {
          ...?store.data['trackingDetails'] as Map?,
          for (final disease in ['Diabète', 'Hypertension', 'Asthme'])
            if (trackingDiseaseVisible(disease))
              disease: {
                for (final entry in fields.entries)
                  if ((widget.spec.blocks[entry.key].title ?? '').startsWith(
                    '$disease · ',
                  ))
                    widget.spec.blocks[entry.key].title!.split(' · ').last:
                        entry.value.text.trim(),
                for (final entry in choices.entries)
                  if ((widget.spec.blocks[entry.key].title ?? '').startsWith(
                    '$disease · ',
                  ))
                    widget.spec.blocks[entry.key].title!.split(' · ').last:
                        entry.value,
                if (disease == 'Diabète' &&
                    choice('Diabète · Type de diabète') == 'Autre')
                  'Type précisé': value('Précisez le type de diabète'),
              },
        });
      }
      final savesGeneralInfo =
          route == '/general-info' && action.route == '/history-allergies';
      final savesProfile =
          route == '/patient/profile' && action.route == '/patient/home';
      if (savesGeneralInfo || savesProfile) {
        for (final (field, max) in [
          ('Taille (cm)', 999.99),
          ('Poids (kg)', 9999.99),
        ]) {
          final input = value(field).replaceAll(',', '.');
          final number = double.tryParse(input);
          if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(input) ||
              number == null ||
              number < 1 ||
              number > max) {
            throw AuthFailure(
              'Renseignez une valeur valide pour $field.',
              'أدخل قيمة صحيحة في الحقل ${tx(field)}.',
            );
          }
        }
      }
      if (!AuthService.demoMode && (savesGeneralInfo || savesProfile)) {
        if (value('Nom complet').isEmpty) {
          throw const AuthFailure(
            'Renseignez votre nom complet.',
            'أدخل اسمك الكامل.',
          );
        }
        final birth = value('Date de naissance').replaceAll(' ', '');
        if (birth.isNotEmpty) {
          final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(birth);
          DateTime? date;
          if (match != null) {
            final day = int.parse(match[1]!);
            final month = int.parse(match[2]!);
            final year = int.parse(match[3]!);
            final candidate = DateTime(year, month, day);
            if (candidate.year == year &&
                candidate.month == month &&
                candidate.day == day) {
              date = candidate;
            }
          }
          if (date == null ||
              date.isAfter(DateTime.now()) ||
              date.year < 1900) {
            throw const AuthFailure(
              'Date de naissance invalide. Utilisez JJ/MM/AAAA, sans date future.',
              'تاريخ الميلاد غير صالح. استخدم يوم/شهر/سنة دون تاريخ مستقبلي.',
            );
          }
        }
        await store.savePatientProfile({
          for (final entry in fields.entries)
            if (widget.spec.blocks[entry.key].title != 'E-mail')
              widget.spec.blocks[entry.key].title!: entry.value.text.trim(),
        });
      }
      if (route == '/pro-login' && action.route == '/moderator-2fa') {
        if (fields.values.any((f) => f.text.trim().isEmpty)) {
          message('Renseignez identifiant et mot de passe pour la simulation.');
          return;
        }
        store.beginModeratorDemo();
      }
      if (route == '/moderator-2fa' && action.route == '/moderator/queue') {
        if (!store.finishModeratorDemo(value('Code de sécurité'))) {
          message('Code de démonstration invalide ou déjà utilisé.');
          return;
        }
      }
      if (AuthService.demoMode &&
          action.route == '/patient/home' &&
          ['/patient-login', '/ready'].contains(route)) {
        store.role = 'patient';
      }
      if (route == '/pro-login' && action.route == '/doctor/requests') {
        store.role = 'doctor';
        store.doctorId = value('Identifiant professionnel') == 'PRO-2042'
            ? 'doctor-demo-2'
            : 'doctor-demo';
      }
      if (route == '/patient/add-measure') {
        final raw = value('Glycémie')
            .replaceAll(',', '.')
            .replaceAll(RegExp(r'\s*g/L\s*$', caseSensitive: false), '');
        final number = double.tryParse(raw);
        DateTime? date = DateTime.tryParse(value('Date et heure'));
        if (number == null || !number.isFinite || number <= 0) {
          message('Entrez une glycémie numérique positive en g/L.');
          return;
        }
        if (date == null || date.isAfter(DateTime.now())) {
          message('Entrez une date passée au format AAAA-MM-JJTHH:MM.');
          return;
        }
        await store.add('measures', {
          'value': number,
          'date': date.toIso8601String(),
          'context': choice('Contexte'),
          'note': value('Symptômes / note'),
        });
      } else if (route == '/patient/ask' && action.route != null) {
        if (fields.values.every((f) => f.text.trim().isEmpty)) {
          message('Renseignez votre question.');
          return;
        }
        await store.add('questions', {
          'text': fields.values.map((f) => f.text.trim()).join('\n'),
          'date': DateTime.now().toIso8601String(),
          'status': 'Enregistrée localement, non transmise',
        });
      } else if (route == '/doctor/reply' || route == '/doctor/ai-draft') {
        await store.set('replyDraft', fields.values.first.text.trim());
      } else if (route == '/doctor/validation' &&
          action.label.contains('envoyer')) {
        message(
          'Envoi indisponible : aucun serveur médical authentifié n’est connecté.',
        );
        return;
      } else if (route.startsWith('/moderator/') &&
          (action.label.startsWith('Confirmer') ||
              action.label.startsWith('Envoyer'))) {
        message(
          'Action distante indisponible : connectez le service de modération.',
        );
        return;
      } else if (route == '/doctor/faq-validation' &&
          action.label.contains('publier')) {
        message('Publication indisponible : connectez le serveur de la FAQ.');
        return;
      }
      await saveForm();
      if (!mounted) return;
      if (route == '/tracking-settings' &&
          ModalRoute.of(context)?.settings.arguments == 'manage' &&
          action.route != null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (!AuthService.demoMode &&
          AppStore.onboardingRoutes.contains(route) &&
          (AppStore.onboardingRoutes.contains(action.route) ||
              (route == '/ready' && action.route == '/patient/home'))) {
        await store.set(
          'onboardingRoute',
          action.route == '/patient/home' ? null : action.route,
        );
      }
      if (!mounted) return;
      if (action.route != null) {
        if (AuthService.demoMode &&
            (route.contains('login') ||
                route.contains('signup') ||
                route.contains('2fa') ||
                route == '/verify-account')) {
          message(
            'Mode démonstration : aucune authentification ni vérification réelle.',
          );
        }
        Navigator.of(context).pushNamed(action.route!);
      } else if (action.label.toLowerCase().contains('traitement') ||
          action.label.toLowerCase().contains('rappel')) {
        await addEntry(
          action.label.toLowerCase().contains('rappel')
              ? 'reminders'
              : 'treatments',
        );
      } else if (action.label == 'Rejeter' && route == '/doctor/ai-draft') {
        await store.set('replyDraft', '');
        if (mounted) Navigator.of(context).pushNamed('/doctor/reply');
      } else {
        message('Service temporairement indisponible.');
      }
    } on AuthFailure catch (error) {
      if (mounted) {
        setState(() => authError = error);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = errorAnchor.currentContext;
          if (mounted && target != null) {
            Scrollable.ensureVisible(
              target,
              duration: const Duration(milliseconds: 200),
              alignment: 0.1,
            );
          }
        });
      }
    } catch (_) {
      if (mounted) message('Échec de l’opération. Réessayez.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget privacyInformation() => TextButton.icon(
    key: const ValueKey('privacy-learn-more'),
    onPressed: () => showPrivacyNotice(context),
    icon: const Icon(Icons.privacy_tip_outlined),
    label: Text(tr('En connaître plus', 'معرفة المزيد')),
  );

  Widget absenceCheckbox(String collection) {
    final declaration = dossierDeclarations[collection]!;
    final hasRecords = store.list(collection).isNotEmpty;
    return CheckboxListTile(
      key: ValueKey(declaration.key),
      title: Text(tr(declaration.fr, declaration.ar)),
      subtitle: hasRecords
          ? Text(
              tr(
                'Des informations sont déjà déclarées dans cette rubrique.',
                'توجد معلومات مسجلة في هذا القسم.',
              ),
            )
          : null,
      value: !hasRecords && store.data[declaration.key] == true,
      onChanged: saving || hasRecords
          ? null
          : (value) async {
              try {
                await store.set(declaration.key, value == true);
              } catch (_) {
                if (mounted) message('Échec de sauvegarde.');
              }
            },
    );
  }

  bool requiredField(String? title) {
    if (['/general-info', '/patient/profile'].contains(route)) {
      return ['Nom complet', 'Taille (cm)', 'Poids (kg)'].contains(title) ||
          (route == '/general-info' &&
              ['Date de naissance', 'Sexe'].contains(title));
    }
    if (!AuthService.demoMode &&
        [
          '/patient-login',
          '/pro-login',
          '/patient-signup',
          '/doctor-access-request',
          '/verify-account',
          '/moderator-2fa',
          '/password-reset',
          '/new-password',
        ].contains(route)) {
      return !optionalFields.contains(title);
    }
    return false;
  }

  Future<void> editHistoryEntry(
    String key,
    int index, {
    bool remove = false,
  }) async {
    final old = store.list(key)[index];
    final signature = jsonEncode(old);
    Map<String, dynamic>? replacement;
    if (remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Supprimer cet élément ?', 'حذف هذا العنصر؟')),
          content: Text(
            tr(
              'Cet élément sera retiré du dossier courant. Les copies déjà jointes à une question resteront inchangées.',
              'سيُحذف هذا العنصر من الملف الحالي. لن تتغير النسخ المرفقة سابقاً بالأسئلة.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tx('Annuler')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Supprimer', 'حذف')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    } else if (key == 'record:Antécédents familiaux' ||
        key == 'record:Allergies' ||
        key == 'record:Chirurgies / hospitalisations') {
      replacement = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => key == 'record:Antécédents familiaux'
            ? FamilyHistoryDialog(initial: old)
            : MedicalHistoryDialog(
                allergy: key == 'record:Allergies',
                initial: old,
              ),
      );
      if (replacement == null) return;
    } else {
      final updated = await showDialog<String>(
        context: context,
        builder: (_) =>
            _HistoryTextDialog(initial: old['text']?.toString() ?? ''),
      );
      if (updated == null) return;
      replacement = {...old, 'text': updated};
    }
    if (!mounted) return;
    setState(() => saving = true);
    try {
      await store.editList(key, (rows) {
        if (index >= rows.length || jsonEncode(rows[index]) != signature) {
          throw StateError('Le dossier a changé. Actualisez.');
        }
        if (remove) {
          rows.removeAt(index);
        } else {
          final updated = {...old, ...replacement!};
          if (old['serverHistory'] is Map) {
            updated['serverHistory'] = {
              ...old['serverHistory'] as Map,
              'label': PatientDossier.historyLabel(updated),
              'note': updated['text'] ?? '',
            };
          }
          rows[index] = updated;
        }
        return rows;
      });
    } catch (_) {
      if (mounted) {
        message('Modification impossible. Actualisez le dossier et réessayez.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> addEntry(String key) async {
    if (key == 'treatments') {
      final plan = CarePlan(store);
      await plan.initialize();
      if (!mounted) return;
      await showTreatmentEditor(context, plan);
      return;
    }
    if ([
      'record:Antécédents familiaux',
      'record:Allergies',
      'record:Chirurgies / hospitalisations',
    ].contains(key)) {
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => key == 'record:Antécédents familiaux'
            ? const FamilyHistoryDialog()
            : MedicalHistoryDialog(allergy: key == 'record:Allergies'),
      );
      if (result != null) {
        try {
          await store.add(key, result);
        } catch (_) {
          if (mounted) message('Échec de sauvegarde.');
        }
      }
      return;
    }
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _HistoryTextDialog(
        initial: '',
        title: tx(
          key.startsWith('record:')
              ? key.substring(7)
              : key == 'reminders'
              ? 'Ajouter un rappel local'
              : 'Ajouter un traitement prescrit',
        ),
      ),
    );
    if (result != null) {
      await store.add(key, {
        'text': result,
        'date': DateTime.now().toIso8601String(),
      });
    }
  }

  Future<void> importFile() async {
    try {
      final result = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result == null || !mounted) return;
      if ((await result.length() ?? 0) > 10 * 1024 * 1024) {
        if (mounted) message('Le document doit faire moins de 10 Mo.');
        return;
      }
      final bytes = await result.readAsBytes();
      if (!mounted) return;
      pickedName = result.name;
      await store.add('documents', {
        'text': pickedName,
        'date': DateTime.now().toIso8601String(),
        'fileBase64': base64Encode(bytes),
        'size': bytes.length,
        if (result.name.toLowerCase().endsWith('.png') ||
            result.name.toLowerCase().endsWith('.jpg') ||
            result.name.toLowerCase().endsWith('.jpeg'))
          'imageBase64': base64Encode(bytes),
      });
      if (mounted) {
        message(
          AuthService.demoMode
              ? 'Document enregistré sur cet appareil.'
              : 'Document enregistré dans votre compte.',
        );
        Navigator.of(context).pushNamed('/patient/documents');
      }
    } catch (_) {
      if (mounted) message('Impossible de sélectionner le fichier.');
    }
  }

  Future<void> capturePrescription({bool report = false}) async {
    final bytes = await showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PrescriptionCamera(report: report),
    );
    if (bytes == null || !mounted) return;
    var name = report
        ? tr('Bilan médical', 'تقرير طبي')
        : tr('Ordonnance', 'وصفة طبية');
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          report
              ? tr('Enregistrer le bilan', 'حفظ التقرير')
              : tr('Enregistrer l’ordonnance', 'حفظ الوصفة'),
        ),
        content: TextFormField(
          initialValue: name,
          onChanged: (value) => name = value,
          decoration: InputDecoration(
            labelText: tr('Nom du document', 'اسم الوثيقة'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tx('Annuler')),
          ),
          TextButton(
            onPressed: () {
              if (name.trim().isNotEmpty) {
                Navigator.pop(ctx, name.trim());
              }
            },
            child: Text(tx('Enregistrer')),
          ),
        ],
      ),
    );
    if (title == null || !mounted) return;
    try {
      await store.add('documents', {
        'text': title,
        'date': DateTime.now().toIso8601String(),
        'source': 'camera',
        if (report) 'category': 'medical_report',
        'imageBase64': base64Encode(bytes),
        'size': bytes.length,
      });
      if (mounted) {
        message(
          report
              ? 'Bilan médical enregistré.'
              : AuthService.demoMode
              ? 'Ordonnance enregistrée sur cet appareil.'
              : 'Ordonnance enregistrée dans votre compte.',
        );
      }
    } catch (_) {
      if (mounted) message('Impossible d’enregistrer la photo. Réessayez.');
    }
  }

  List<Map<String, dynamic>> get datedMeasures =>
      store
          .list('measures')
          .where(
            (m) =>
                m['date'] is String &&
                DateTime.tryParse(m['date'] as String) != null,
          )
          .toList()
        ..sort(
          (a, b) =>
              DateTime.parse(b['date'] as String)
                  .compareTo(DateTime.parse(a['date'] as String)),
        );

  List<Map<String, dynamic>> get measures {
    final list = datedMeasures;
    final filter = choice('Filtres');
    final days = filter == '30 j'
        ? 30
        : filter == '3 mois'
        ? 90
        : 7;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    list.removeWhere(
      (m) => DateTime.parse(m['date'] as String).isBefore(cutoff),
    );
    if (filter == 'Contexte') {
      list.removeWhere(
        (m) => m['context'] != (store.data['historyContext'] ?? 'À jeun'),
      );
    }
    list.sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    return list;
  }

  List<Widget> trackingSections(BuildContext context) {
    if (store.patientDiseases.isEmpty) {
      return [
        MsInfoCard(
          title: tr('Aucune maladie sélectionnée', 'لم يتم اختيار مرض'),
          subtitle: tr(
            'Ajoutez une maladie pour personnaliser votre suivi.',
            'أضف مرضاً لتخصيص متابعتك.',
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pushNamed('/patient/diseases'),
          icon: const Icon(Icons.add),
          label: Text(tr('Ajouter une maladie', 'إضافة مرض')),
        ),
      ];
    }
    final result = <Widget>[];
    var first = true;
    for (var i = 0; i < widget.spec.blocks.length; i++) {
      final block = widget.spec.blocks[i];
      if (block.kind == BlockKind.sectionTitle) {
        final disease = block.title!;
        final indices = <int>[];
        var next = i + 1;
        while (next < widget.spec.blocks.length &&
            widget.spec.blocks[next].kind != BlockKind.sectionTitle &&
            widget.spec.blocks[next].kind != BlockKind.button) {
          indices.add(next++);
        }
        i = next - 1;
        if (!trackingDiseaseVisible(disease)) continue;
        final basics = indices
            .where(
              (j) =>
                  (widget.spec.blocks[j].title ?? '').contains(
                    'Type de diabète',
                  ) ||
                  widget.spec.blocks[j].title ==
                      'Précisez le type de diabète' ||
                  (widget.spec.blocks[j].title ?? '').endsWith(
                    'Année du diagnostic',
                  ),
            )
            .toList();
        final advanced = indices.where((j) => !basics.contains(j)).toList();
        List<Widget> inputs(List<int> group) => [
          for (final j in group)
            if (widget.spec.blocks[j].title != 'Précisez le type de diabète' ||
                choice('Diabète · Type de diabète') == 'Autre')
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: render(context, j) ?? const SizedBox.shrink(),
              ),
        ];
        result.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: ExpansionTile(
              key: PageStorageKey('tracking:$disease'),
              initiallyExpanded: first,
              leading: Icon(
                disease == 'Diabète'
                    ? Icons.water_drop_outlined
                    : disease == 'Hypertension'
                    ? Icons.favorite_border
                    : Icons.air,
                color: AppColors.primary,
              ),
              title: Text(
                diseaseLabel(disease),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                tr(
                  'Diagnostic et suivi prescrit',
                  'التشخيص والمتابعة الموصوفة',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              children: [
                ...inputs(basics),
                if (advanced.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: ExpansionTile(
                      title: Text(
                        tr(
                          'Détails du suivi médical',
                          'تفاصيل المتابعة الطبية',
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: inputs(advanced),
                    ),
                  ),
              ],
            ),
          ),
        );
        first = false;
      } else if (block.kind == BlockKind.info) {
        result.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: MsInfoCard(
              title: block.title,
              subtitle: block.subtitle,
              icon: Icons.info_outline,
            ),
          ),
        );
      } else if (block.kind == BlockKind.button) {
        result.add(render(context, i)!);
      }
    }
    return result;
  }

  Widget? render(BuildContext context, int index) {
    final b = widget.spec.blocks[index];
    if (route == '/patient/record' && b.kind == BlockKind.progress) {
      return MsInfoCard(
        icon: Icons.folder_outlined,
        title: tr('Un dossier personnel', 'ملف شخصي'),
        subtitle: tr(
          '${store.patientDiseases.length} suivi${store.patientDiseases.length > 1 ? 's' : ''} choisi${store.patientDiseases.length > 1 ? 's' : ''}. Vous pouvez enrichir votre dossier à tout moment.',
          '${store.patientDiseases.length} متابعة مختارة. يمكنك إكمال ملفك في أي وقت.',
        ),
      );
    }
    if (route == '/consent' &&
        b.kind == BlockKind.info &&
        b.title == 'Loi 09-08 et données personnelles') {
      return privacyInformation();
    }
    if (route == '/consent' && b.kind == BlockKind.info) {
      return ExpansionTile(
        title: Text(tx(b.title)),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              tx(b.subtitle),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      );
    }
    if (route == '/tracking-settings') {
      String? disease;
      for (var i = 0; i <= index; i++) {
        final block = widget.spec.blocks[i];
        if (block.kind == BlockKind.sectionTitle &&
            ['Diabète', 'Hypertension', 'Asthme'].contains(block.title)) {
          disease = block.title;
        }
      }
      if (b.kind != BlockKind.button &&
          disease != null &&
          !trackingDiseaseVisible(disease)) {
        return const SizedBox.shrink();
      }
    }
    if (route == '/tracking-settings' &&
        b.title == 'Précisez le type de diabète' &&
        choice('Diabète · Type de diabète') != 'Autre') {
      return const SizedBox.shrink();
    }
    if (b.title == 'Informations facultatives') {
      return ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Text(
          tx('Informations facultatives'),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          tr(
            'À compléter maintenant ou plus tard dans Mon profil.',
            'يمكن إكمالها الآن أو لاحقاً في ملفي الشخصي.',
          ),
        ),
        trailing: Icon(optionalExpanded ? Icons.remove : Icons.add),
        onExpansionChanged: (expanded) =>
            setState(() => optionalExpanded = expanded),
        children: [
          for (var j = 0; j < widget.spec.blocks.length; j++)
            if (optionalFields.contains(widget.spec.blocks[j].title) &&
                optionalExpanded)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: render(context, j)!,
              ),
        ],
      );
    }
    if (b.kind == BlockKind.field &&
        optionalFields.contains(b.title) &&
        !optionalExpanded) {
      return const SizedBox.shrink();
    }
    if (b.kind == BlockKind.field && b.title == 'Sexe') {
      final controller = fields[index]!;
      final previous = controller.text;
      final selected = ['Masculin', 'Homme', 'ذكر'].contains(previous)
          ? 'Masculin'
          : ['Féminin', 'Femme', 'أنثى'].contains(previous)
          ? 'Féminin'
          : null;
      return DropdownButtonFormField<String>(
        initialValue: selected,
        decoration: InputDecoration(
          labelText: '${tx('Sexe')}${requiredField('Sexe') ? ' *' : ''}',
        ),
        items: [
          DropdownMenuItem(
            value: 'Masculin',
            child: Text(tr('Masculin', 'ذكر')),
          ),
          DropdownMenuItem(
            value: 'Féminin',
            child: Text(tr('Féminin', 'أنثى')),
          ),
        ],
        onChanged: (value) => setState(() {
          controller.text = value ?? '';
          authError = null;
        }),
      );
    }
    if (b.kind == BlockKind.text && b.subtitle == 'Mot de passe oublié ?') {
      return TextButton(
        onPressed: saving
            ? null
            : () => Navigator.of(context).pushNamed('/password-reset'),
        child: Text(tr('Mot de passe oublié ?', 'نسيت كلمة المرور؟')),
      );
    }
    if (b.kind == BlockKind.field) {
      return Column(
        key: b.title == 'Précisez le type de diabète'
            ? otherDiabetesAnchor
            : null,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tx(
                  route == '/tracking-settings'
                      ? (b.title ?? '').split(' · ').last
                      : b.title ?? '',
                ) +
                (requiredField(b.title) ? ' *' : ''),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 7),
          TextField(
            key: PageStorageKey('field:$route:$index'),
            controller: fields[index],
            focusNode: b.title == 'Précisez le type de diabète'
                ? otherDiabetesFocus
                : null,
            textInputAction: b.title == 'Recherche'
                ? TextInputAction.search
                : null,
            onSubmitted: b.title == 'Recherche'
                ? (_) => FocusScope.of(context).unfocus()
                : null,
            readOnly:
                !AuthService.demoMode &&
                route == '/patient/profile' &&
                b.title == 'E-mail',
            obscureText: b.obscure && !visiblePasswords.contains(index),
            autocorrect: !b.obscure && b.title != 'E-mail',
            enableSuggestions: !b.obscure,
            keyboardType: b.title == 'E-mail'
                ? TextInputType.emailAddress
                : (b.title == 'Code de vérification' ||
                      b.title == 'Code de sécurité')
                ? TextInputType.number
                : ['Glycémie', 'Taille (cm)', 'Poids (kg)'].contains(b.title)
                ? const TextInputType.numberWithOptions(decimal: true)
                : null,
            onChanged: (_) => setState(() => authError = null),
            decoration: InputDecoration(
              prefixIcon: b.title == 'Recherche'
                  ? const Icon(Icons.search)
                  : null,
              hintText: b.title == 'Date de naissance'
                  ? 'JJ/MM/AAAA'
                  : tx(b.subtitle),
              suffixIcon: b.title == 'Recherche'
                  ? (fields[index]!.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: tr('Effacer la recherche', 'مسح البحث'),
                            icon: const Icon(Icons.clear),
                            onPressed: () =>
                                setState(() => fields[index]!.clear()),
                          ))
                  : b.title == 'Date de naissance'
                  ? IconButton(
                      tooltip: tr(
                        'Choisir la date de naissance',
                        'اختيار تاريخ الميلاد',
                      ),
                      icon: const Icon(Icons.calendar_month_outlined),
                      onPressed: () async {
                        final parts = fields[index]!.text
                            .replaceAll(' ', '')
                            .split('/');
                        final today = DateUtils.dateOnly(DateTime.now());
                        DateTime initial = DateTime(
                          today.year - 18,
                          today.month,
                          today.day,
                        );
                        if (parts.length == 3) {
                          final parsed = DateTime.tryParse(
                            '${parts[2]}-${parts[1]}-${parts[0]}',
                          );
                          if (parsed != null &&
                              !parsed.isAfter(today) &&
                              parsed.year >= 1900) {
                            initial = parsed;
                          }
                        }
                        final date = await showDatePicker(
                          context: context,
                          initialDate: initial,
                          firstDate: DateTime(1900),
                          lastDate: today,
                          initialDatePickerMode: DatePickerMode.year,
                        );
                        if (date != null && mounted) {
                          setState(() {
                            fields[index]!.text =
                                '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
                            authError = null;
                          });
                        }
                      },
                    )
                  : b.obscure
                  ? IconButton(
                      tooltip: visiblePasswords.contains(index)
                          ? tr('Masquer le mot de passe', 'إخفاء كلمة المرور')
                          : tr('Afficher le mot de passe', 'إظهار كلمة المرور'),
                      onPressed: () => setState(() {
                        visiblePasswords.contains(index)
                            ? visiblePasswords.remove(index)
                            : visiblePasswords.add(index);
                      }),
                      icon: Icon(
                        visiblePasswords.contains(index)
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    )
                  : null,
            ),
          ),
        ],
      );
    }
    if (b.kind == BlockKind.button) {
      final action = b.actions.isNotEmpty
          ? b.actions.first
          : SpecAction(label: b.title ?? 'Continuer');
      if (action.label == 'Photographier une ordonnance' ||
          action.label == 'Scanner un bilan médical') {
        return OutlinedButton.icon(
          onPressed: saving
              ? null
              : () => capturePrescription(
                  report: action.label == 'Scanner un bilan médical',
                ),
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(tx(action.label)),
        );
      }
      if (route == '/tracking-settings' &&
          ModalRoute.of(context)?.settings.arguments == 'manage') {
        return ElevatedButton.icon(
          onPressed: saving ? null : () => act(action),
          icon: const Icon(Icons.check),
          label: Text(tr('Enregistrer mes suivis', 'حفظ متابعاتي')),
        );
      }
      if (action.label == 'Renvoyer le code' ||
          action.label == 'Vérifier mon email') {
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: saving ? null : () => act(action),
            child: Text(tx(action.label)),
          ),
        );
      }
      if (action.label == 'Utiliser la biométrie / passkey' ||
          action.label == 'Créer un compte' ||
          action.label == 'Je le ferai plus tard' ||
          action.label == 'Ajouter un rappel' ||
          action.label == 'Ajouter un traitement prescrit') {
        return OutlinedButton(
          onPressed: saving ? null : () => act(action),
          child: Text(tx(action.label)),
        );
      }
      final primaryButton = ElevatedButton(
        onPressed: saving
            ? null
            : () => act(
                b.actions.isNotEmpty
                    ? b.actions.first
                    : SpecAction(label: b.title ?? 'Continuer'),
              ),
        child: Text(
          tx(
            b.actions.isNotEmpty
                ? b.actions.first.label
                : b.title ?? 'Continuer',
          ),
        ),
      );
      if (route == '/patient-signup' && action.route == '/verify-account') {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            privacyInformation(),
            CheckboxListTile(
              key: const ValueKey('privacy-notice-accepted'),
              value: privacyAccepted,
              onChanged: saving
                  ? null
                  : (v) => setState(() => privacyAccepted = v == true),
              title: Text(
                tr(
                  'J’ai lu la notice et j’accepte le traitement de mes données pour la gestion de mon compte et de mon dossier de suivi. *',
                  'قرأت الإشعار وأوافق على معالجة بياناتي لتدبير حسابي وملف متابعتي. *',
                ),
              ),
            ),
            primaryButton,
          ],
        );
      }
      return primaryButton;
    }
    if (b.kind == BlockKind.pills && b.title == 'Langue') {
      return MsCard(
        border: true,
        shadow: false,
        radius: 16,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tx('Langue'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in b.items)
                  ChoiceChip(
                    label: Text(item.title),
                    selected: (item.title == 'العربية') == isArabic,
                    onSelected: (_) => store.set(
                      'language',
                      item.title == 'العربية' ? 'ar' : 'fr',
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    if (b.kind == BlockKind.pills) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (b.title != null) Text(tx(b.title!)),
          Wrap(
            spacing: 8,
            children: [
              for (final item in b.items)
                ChoiceChip(
                  label: Text(tx(item.title)),
                  selected: b.title == 'Langue'
                      ? (item.title == 'العربية') == isArabic
                      : choices[index] == item.title,
                  onSelected: (_) {
                    if (b.title == 'Actions rapides') {
                      Navigator.of(context).pushNamed(
                        item.title.contains('Mesure')
                            ? '/patient/add-measure'
                            : item.title.contains('Historique')
                            ? '/patient/history'
                            : '/patient/reminders',
                      );
                    } else if (b.title == 'Langue') {
                      store.set(
                        'language',
                        item.title == 'العربية' ? 'ar' : 'fr',
                      );
                    } else if (route == '/patient/history' &&
                        item.title == 'Contexte') {
                      showDialog<String>(
                        context: context,
                        builder: (ctx) => SimpleDialog(
                          title: Text(tx('Filtrer par contexte')),
                          children: [
                            for (final c in [
                              'À jeun',
                              'Avant repas',
                              'Après repas',
                            ])
                              SimpleDialogOption(
                                onPressed: () => Navigator.pop(ctx, c),
                                child: Text(tx(c)),
                              ),
                          ],
                        ),
                      ).then((selected) async {
                        if (selected == null || !mounted) return;
                        await store.set('historyContext', selected);
                        if (mounted) {
                          setState(() => choices[index] = item.title);
                        }
                      });
                    } else {
                      setState(() => choices[index] = item.title);
                      if (b.title == 'Diabète · Type de diabète' &&
                          item.title == 'Autre') {
                        revealFormField(
                          otherDiabetesAnchor,
                          otherDiabetesFocus,
                        );
                      }
                    }
                  },
                ),
            ],
          ),
        ],
      );
    }
    if (b.kind == BlockKind.chart) {
      final values = measures
          .where(
            (m) =>
                m['value'] is num &&
                (m['value'] as num).isFinite &&
                (m['value'] as num) >= 0,
          )
          .take(7)
          .toList()
          .reversed
          .toList();
      if (values.isEmpty) {
        return MsInfoCard(
          title: 'Aucune mesure enregistrée',
          subtitle: 'Ajoutez une mesure pour afficher la tendance.',
        );
      }
      final max = math.max(
        1.0,
        values.map((m) => (m['value'] as num).toDouble()).reduce(math.max),
      );
      return MsCard(
        child: Column(
          children: [
            Text(tx(b.title ?? 'Mesures')),
            SizedBox(
              height: 160,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final m in values)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(tx('${m['value']}')),
                          Container(
                            width: 18,
                            height: 95 * (m['value'] as num) / max,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          Text(
                            measurementDay(m['date'] as String),
                            style: const TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Text(tx('Glycémie en g/L • mesures saisies')),
          ],
        ),
      );
    }
    if (b.kind == BlockKind.cards) {
      if (route == '/patient/record') {
        final rows = [
          (
            tr('Mes maladies', 'أمراضي'),
            store.patientDiseases.map(diseaseLabel).join(' · '),
            Icons.favorite_border_rounded,
            '/patient/diseases',
          ),
          (
            tr('Traitements', 'العلاجات'),
            tr(
              '${store.list('treatments').where((r) => r['active'] != false).length} en cours',
              '${store.list('treatments').where((r) => r['active'] != false).length} جارية',
            ),
            Icons.medication_outlined,
            '/patient/treatments',
          ),
          (
            tr('Allergies', 'الحساسية'),
            tr(
              '${store.list('record:Allergies').length} renseignées',
              '${store.list('record:Allergies').length} مسجلة',
            ),
            Icons.shield_outlined,
            '/history-allergies',
          ),
          (
            tr('Documents', 'الوثائق'),
            tr(
              '${store.list('documents').length} enregistrés',
              '${store.list('documents').length} محفوظة',
            ),
            Icons.description_outlined,
            '/patient/documents',
          ),
        ];
        return MsCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final row in rows)
                ListTile(
                  leading: Icon(row.$3),
                  title: Text(row.$1),
                  subtitle: Text(
                    row.$2.isEmpty
                        ? tr('Aucune maladie sélectionnée', 'لم يتم اختيار مرض')
                        : row.$2,
                  ),
                  trailing: Icon(
                    isArabic ? Icons.chevron_left : Icons.chevron_right,
                  ),
                  onTap: () => Navigator.of(context).pushNamed(row.$4),
                ),
            ],
          ),
        );
      }
      if (route == '/consent') {
        return Column(
          children: [
            for (final item in b.items)
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text(tx(item.title)),
                      subtitle: Text(
                        item.title == 'Partage avec un spécialiste'
                            ? tr(
                                'Pour les informations choisies dans une demande.',
                                'للمعلومات المختارة ضمن طلب.',
                              )
                            : tr(
                                'Choisir les documents avant tout partage.',
                                'اختيار الوثائق قبل أي مشاركة.',
                              ),
                      ),
                      value:
                          store.data['selection:/consent:${item.title}'] ==
                          true,
                      onChanged: saving
                          ? null
                          : (value) async {
                              try {
                                await store.set(
                                  'selection:/consent:${item.title}',
                                  value,
                                );
                              } catch (_) {
                                if (mounted) message('Échec de sauvegarde.');
                              }
                            },
                    ),
                    ExpansionTile(
                      shape: const Border(),
                      collapsedShape: const Border(),
                      title: Text(
                        tr('Comprendre ce choix', 'فهم هذا الاختيار'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                      children: [
                        Text(
                          tx(item.subtitle),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      }
      if (route == '/treatments-setup') {
        return Column(
          children: [
            absenceCheckbox('treatments'),
            entries(store.list('treatments')),
          ],
        );
      }
      if (route == '/patient/reminders') {
        return Text(
          tx(
            'Les rappels locaux ne déclenchent pas encore de notification système.',
          ),
        );
      }
      if (route == '/patient/request-status') {
        return entries(store.list('questions'));
      }
      if (route == '/patient/validated-answer') {
        return MsInfoCard(
          title: 'Aucune réponse reçue',
          subtitle: 'Le serveur médical n’est pas connecté.',
        );
      }
      if (route == '/patient/history') {
        return entries(
          measures
              .map(
                (m) => {
                  'text': '${m['value']} g/L · ${m['context']}\n${m['note']}',
                  'date': m['date'],
                },
              )
              .toList(),
        );
      }
      if (route == '/patient/documents') {
        return entries(store.list('documents'));
      }
      if (route == '/patient/treatments') {
        return entries(store.list('treatments'));
      }
      if (route == '/doctor/validation') {
        return MsInfoCard(
          title: 'Version à valider',
          subtitle:
              store.data['replyDraft'] as String? ??
              'Rédigez une réponse avant la validation.',
        );
      }
      if ((route == '/patient/home' || route == '/patient/diabetes') &&
          b.items.any(
            (i) => i.title == 'Diabète' || i.title == 'Dernière mesure',
          )) {
        final all = datedMeasures;
        return MsSpecCardList(
          items: [
            for (final i in b.items)
              SpecItem(
                title: i.title,
                value: summary(all, i.title),
                subtitle: 'Mesures enregistrées sur cet appareil',
                route:
                    i.route ??
                    (i.title == 'Hypertension'
                        ? '/patient/hypertension'
                        : i.title == 'Asthme'
                        ? '/patient/asthma'
                        : null),
                icon: i.icon,
              ),
          ],
        );
      }
      var items = b.items;
      final query = value('Recherche');
      if (query.isNotEmpty) {
        items = items
            .where(
              (i) => matchesSearch(
                '${tx(i.title)} ${tx(i.subtitle)} ${i.title} ${i.subtitle}',
                query,
              ),
            )
            .toList();
      }
      if (route == '/patient/faq' && choice('Filtres') != 'Tout') {
        final selected = choice('Filtres') == 'HTA'
            ? 'Hypertension'
            : choice('Filtres');
        items = items
            .where((i) => '${i.title} ${i.subtitle}'.contains(selected))
            .toList();
      }
      return Column(
        children: [
          if (query.trim().isNotEmpty && items.isEmpty)
            MsEmptyState(
              icon: Icons.search_off,
              title: tr('Aucun résultat', 'لا توجد نتائج'),
              subtitle: tr(
                'Essayez un autre mot-clé ou effacez la recherche.',
                'جرب كلمة أخرى أو امسح البحث.',
              ),
            ),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                children: [
                  if (route == '/history-allergies')
                    absenceCheckbox('record:${item.title}'),
                  MsCard(
                    border: true,
                    shadow: route != '/history-allergies',
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      tileColor: Theme.of(context).colorScheme.surface,
                      leading: item.icon == null
                          ? null
                          : Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Icon(
                                item.icon,
                                color: AppColors.textPrimary,
                                size: 20,
                              ),
                            ),
                      title: Text(
                        tx(item.title),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        tx(
                          route == '/history-allergies'
                              ? store
                                    .list('record:${item.title}')
                                    .map((e) => e['text'])
                                    .join('\n')
                              : [
                                  item.value,
                                  item.subtitle,
                                ].whereType<String>().join('\n'),
                        ),
                        style: const TextStyle(fontSize: 12, height: 1.5),
                      ),
                      trailing: item.route == null
                          ? ([
                                  '/diseases',
                                  '/consent',
                                  '/patient/privacy',
                                  '/moderator/assign',
                                ].contains(route)
                                ? Icon(
                                    (store.data['selection:$route:${item.title}']
                                                as bool? ??
                                            false)
                                        ? Icons.check_circle
                                        : Icons.radio_button_unchecked,
                                  )
                                : item.badge == null
                                ? null
                                : ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 96,
                                    ),
                                    child: MsPill(label: item.badge!),
                                  ))
                          : const Icon(Icons.chevron_right),
                      onTap: () {
                        if ([
                          '/diseases',
                          '/consent',
                          '/patient/privacy',
                          '/moderator/assign',
                        ].contains(route)) {
                          final key = 'selection:$route:${item.title}';
                          store
                              .set(key, !(store.data[key] as bool? ?? false))
                              .catchError((_) {
                                if (mounted) message('Échec de sauvegarde.');
                              });
                          return;
                        }
                        if (route == '/history-allergies') {
                          addEntry('record:${item.title}');
                          return;
                        }
                        if (route == '/treatments-setup') {
                          addEntry('treatments');
                          return;
                        }
                        if (route == '/patient/add-document') {
                          if (item.title.contains('Scanner')) {
                            capturePrescription(
                              report: item.title == 'Scanner un bilan médical',
                            );
                            return;
                          }
                          importFile();
                          return;
                        }
                        if (item.route != null) {
                          Navigator.of(context).pushNamed(item.route!);
                          return;
                        }
                        showDialog<void>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(
                              tx(item.title),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            content: Text(
                              tx(
                                [
                                  item.value,
                                  item.subtitle,
                                  'Contenu de démonstration.',
                                ].whereType<String>().join('\n'),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: Text(tx('Fermer')),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  if (route == '/history-allergies')
                    for (
                      var recordIndex = 0;
                      recordIndex < store.list('record:${item.title}').length;
                      recordIndex++
                    )
                      ListTile(
                        title: Text(
                          store
                                  .list(
                                    'record:${item.title}',
                                  )[recordIndex]['text']
                                  ?.toString() ??
                              '',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: tr('Modifier', 'تعديل'),
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: saving
                                  ? null
                                  : () => editHistoryEntry(
                                      'record:${item.title}',
                                      recordIndex,
                                    ),
                            ),
                            IconButton(
                              tooltip: tr('Supprimer', 'حذف'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: saving
                                  ? null
                                  : () => editHistoryEntry(
                                      'record:${item.title}',
                                      recordIndex,
                                      remove: true,
                                    ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
        ],
      );
    }
    if (b.kind == BlockKind.hero &&
        (route == '/patient/reminders' || route == '/patient/home')) {
      final plan = CarePlan(store);
      final now = DateTime.now();
      final today = now.toIso8601String().substring(0, 10);
      final pending =
          store
              .list('reminders')
              .where(
                (r) =>
                    plan.configured(r) &&
                    r['enabled'] != false &&
                    r['completedDate'] != today &&
                    !(r['recurrence'] == 'weekdays' && now.weekday > 5),
              )
              .toList()
            ..sort(
              (a, b) => (a['time'] as String).compareTo(b['time'] as String),
            );
      return InkWell(
        onTap: () => Navigator.of(context).pushNamed('/patient/reminders'),
        child: pending.isEmpty
            ? MsInfoCard(
                title: tr(
                  'Aucun rappel à suivre aujourd’hui',
                  'لا توجد تذكيرات للمتابعة اليوم',
                ),
                subtitle: tr('Ouvrir mes rappels', 'فتح تذكيراتي'),
              )
            : MsHeroCard(
                title: tr(
                  'Rappels à suivre : ${pending.length}',
                  'تذكيرات للمتابعة: ${pending.length}',
                ),
                subtitle: tx('Aujourd’hui'),
                items: [
                  for (final r in pending.take(3))
                    SpecItem(title: plan.title(r), value: r['time'] as String),
                ],
              ),
      );
    }
    return null;
  }

  String summary(List<Map<String, dynamic>> all, String disease) {
    final rows = all.where(
      (m) =>
          (m['disease'] ?? 'Diabète') ==
          (disease == 'Dernière mesure' ? 'Diabète' : disease),
    );
    if (rows.isEmpty) return 'Aucune mesure';
    final latest = rows.first;
    return measurementLabel(latest);
  }

  Future<void> deleteDocument(Map<String, dynamic> document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Supprimer ce document ?', 'حذف هذه الوثيقة؟')),
        content: Text(
          tr(
            'Le document sera retiré du dossier courant. Les copies déjà jointes à une question ne seront pas modifiées.',
            'ستُحذف الوثيقة من الملف الحالي. لن تتغير النسخ المرفقة سابقاً بالأسئلة.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tx('Annuler')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Supprimer', 'حذف')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => saving = true);
    try {
      await store.editList('documents', (rows) {
        final index = rows.indexWhere(
          (row) => jsonEncode(row) == jsonEncode(document),
        );
        if (index < 0) throw StateError('Document déjà modifié.');
        rows.removeAt(index);
        return rows;
      });
    } catch (_) {
      if (mounted) {
        message(
          'Impossible de supprimer le document. Actualisez et réessayez.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget entries(List<Map<String, dynamic>> list) => list.isEmpty
      ? MsEmptyState(
          icon: route == '/patient/documents'
              ? Icons.description_outlined
              : Icons.folder_open_outlined,
          title: tx('Aucun élément enregistré'),
          subtitle: route == '/patient/documents'
              ? tr(
                  'Vos ordonnances et documents de santé trouveront leur place ici.',
                  'ستجد وصفاتك ووثائقك الصحية مكانها هنا.',
                )
              : tr(
                  'Les éléments que vous ajoutez apparaîtront ici.',
                  'ستظهر هنا العناصر التي تضيفها.',
                ),
        )
      : Column(
          children: [
            for (final e
                in [...list]..sort(
                  (a, b) => (b['date'] as String? ?? '').compareTo(
                    a['date'] as String? ?? '',
                  ),
                ))
              Card(
                child: ListTile(
                  title: Text(e['text'] as String? ?? ''),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (e['fileBase64'] is String ||
                          e['imageBase64'] is String)
                        IconButton(
                          tooltip: tr('Télécharger', 'تنزيل'),
                          icon: const Icon(Icons.download_outlined),
                          onPressed: () async {
                            try {
                              await FilePicker.saveFile(
                                fileName:
                                    e['text'] as String? ?? 'document.png',
                                bytes: base64Decode(
                                  (e['fileBase64'] ?? e['imageBase64'])
                                      as String,
                                ),
                              );
                            } catch (_) {
                              if (mounted) {
                                message(
                                  'Impossible de télécharger le document.',
                                );
                              }
                            }
                          },
                        ),
                      if (route == '/patient/documents')
                        IconButton(
                          tooltip: tr('Supprimer', 'حذف'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: saving ? null : () => deleteDocument(e),
                        ),
                    ],
                  ),
                  onTap: e['imageBase64'] is! String
                      ? null
                      : () {
                          try {
                            final bytes = base64Decode(
                              e['imageBase64'] as String,
                            );
                            showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  e['text'] as String? ?? tx('Ordonnance'),
                                ),
                                content: SizedBox(
                                  width: 480,
                                  child: InteractiveViewer(
                                    child: Image.memory(
                                      bytes,
                                      errorBuilder: (_, error, stack) => Text(
                                        tr(
                                          'Photo illisible.',
                                          'تعذر عرض الصورة.',
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                actions: [
                                  if (AuthService.instance.role == 'patient')
                                    TextButton(
                                      onPressed: () =>
                                          showPhotoOcrDialog(ctx, bytes),
                                      child: Text(
                                        tr('Lire et traduire', 'قراءة وترجمة'),
                                      ),
                                    ),
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: Text(tx('Fermer')),
                                  ),
                                ],
                              ),
                            );
                          } catch (_) {
                            message('Photo illisible.');
                          }
                        },
                  subtitle: Text(
                    tx([e['date'], e['status']].whereType<String>().join('\n')),
                  ),
                ),
              ),
          ],
        );
  @override
  Widget build(BuildContext context) => widget.builder(context, this);
}

class _HistoryTextDialog extends StatefulWidget {
  const _HistoryTextDialog({required this.initial, this.title});
  final String initial;
  final String? title;
  @override
  State<_HistoryTextDialog> createState() => _HistoryTextDialogState();
}

class _HistoryTextDialogState extends State<_HistoryTextDialog> {
  late final controller = TextEditingController(text: widget.initial);
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.title ?? tr('Modifier les informations', 'تعديل المعلومات'),
    ),
    content: Form(
      key: form,
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: tr('Informations *', 'المعلومات *'),
        ),
        minLines: 2,
        maxLines: 6,
        maxLength: 4000,
        validator: (v) => (v ?? '').trim().isEmpty
            ? tr('Champ obligatoire', 'حقل إلزامي')
            : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tx('Annuler')),
      ),
      TextButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, controller.text.trim());
          }
        },
        child: Text(tr('Enregistrer', 'حفظ')),
      ),
    ],
  );
}
