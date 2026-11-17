import 'dossier_declarations.dart';

import 'dart:convert';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'auth_service.dart';
import 'patient_dossier.dart';

/// Account-scoped storage with remote patient dossier persistence.
class AppStore extends ChangeNotifier {
  AppStore._();
  static final instance = AppStore._();
  SharedPreferences? _prefs;
  final _secure = const FlutterSecureStorage();
  String _storageKey = 'medisuivi.secure.v2';
  Future<void>? _pendingWrite;
  String? role;
  String doctorId = 'doctor-demo';
  String? moderatorDemoCode;
  void beginModeratorDemo() {
    role = null;
    moderatorDemoCode = (100000 + Random.secure().nextInt(900000)).toString();
    notifyListeners();
  }

  bool finishModeratorDemo(String code) {
    if (moderatorDemoCode == null || code != moderatorDemoCode) return false;
    moderatorDemoCode = null;
    role = 'moderator';
    notifyListeners();
    return true;
  }

  bool get isDemo => AuthService.demoMode;
  Future<void> enterAccount() async {
    final auth = AuthService.instance;
    if (auth.user == null || auth.role == null) return;
    final pending = _pendingWrite;
    if (pending != null) await pending;
    final language = data['language'] ?? auth.user!['language'] ?? 'fr';
    role = null;
    data = {};
    // Keep accounts and API environments separate from the original demo data.
    _storageKey =
        'medisuivi.account.v1:${Uri.encodeComponent(auth.baseUrl)}:${auth.user!['id']}';
    await load();
    if (!isDemo && auth.role == 'patient') {
      data = await PatientDossier.load(data);
      await _secure.write(key: _storageKey, value: jsonEncode(data));
    }
    data['language'] ??= language;
    role = auth.role;
    doctorId = '${auth.user!['id']}';
    notifyListeners();
  }

  Future<void> flush() async {
    final pending = _pendingWrite;
    if (pending != null) await pending;
  }

  Future<void> forgetCurrentAccount() async {
    await flush();
    final language = data['language'];
    try {
      await _secure.delete(key: _storageKey);
    } finally {
      role = null;
      data = {'language': language};
      _storageKey = 'medisuivi.secure.v2';
      try {
        await AuthService.instance.clear();
      } finally {
        notifyListeners();
      }
    }
  }

  Future<void> signOut() async {
    role = null;
    moderatorDemoCode = null;
    final pending = _pendingWrite;
    if (pending != null) await pending;
    final language = data['language'];
    data = {'language': language};
    _storageKey = 'medisuivi.secure.v2';
    // Keep the original prototype collection intact if language/preferences
    // are edited on the signed-out screens.
    try {
      await load();
      if (language != null) data['language'] = language;
      notifyListeners();
    } finally {
      try {
        await AuthService.instance.logout();
      } on AuthFailure {
        /* Local session is cleared even when revocation is unavailable. */
      }
    }
  }

  Map<String, dynamic> data = {};
  static const supportedDiseases = ['Diabète', 'Hypertension', 'Asthme'];

  List<String> get patientDiseases {
    // Explicit choices take precedence over any historical measurements.
    if (supportedDiseases.any(
      (d) => data.containsKey('selection:/diseases:$d'),
    )) {
      return supportedDiseases
          .where((d) => data['selection:/diseases:$d'] == true)
          .toList();
    }
    // Preserve pre-onboarding records without inventing a new diagnosis.
    final recorded = list('measures')
        .map((m) => m['disease'] ?? 'Diabète')
        .toSet();
    return supportedDiseases.where(recorded.contains).toList();
  }

  Future<void> savePatientDiseases(
    Set<String> diseases, {
    bool noKnownDiseases = false,
  }) {
    if ((diseases.isEmpty && !noKnownDiseases) ||
        (diseases.isNotEmpty && noKnownDiseases) ||
        diseases.any((d) => !supportedDiseases.contains(d))) {
      throw ArgumentError('Sélectionnez au moins une maladie proposée.');
    }
    return _update(() {
      if (role != 'patient') throw StateError('Accès refusé');
      return {
        ...data,
        'noKnownDiseases': noKnownDiseases,
        for (final d in supportedDiseases)
          'selection:/diseases:$d': diseases.contains(d),
      };
    });
  }

  static const onboardingRoutes = {
    '/diseases',
    '/general-info',
    '/history-allergies',
    '/treatments-setup',
    '/tracking-settings',
    '/documents-onboarding',
    '/consent',
    '/ready',
  };
  String get patientStartRoute {
    final saved = data['onboardingRoute'];
    return saved is String && onboardingRoutes.contains(saved)
        ? saved
        : '/patient/home';
  }

  Future<void> load() async {
    final pending = _pendingWrite;
    if (pending != null) await pending;
    _prefs = await SharedPreferences.getInstance();
    final secureRaw = await _secure.read(key: _storageKey);
    final legacy = _storageKey == 'medisuivi.secure.v2'
        ? _prefs!.getString('medisuivi.local.v1')
        : null;
    final raw = secureRaw ?? legacy;
    Map<String, dynamic> validated = {};
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map<String, dynamic>) throw const FormatException();
        for (final key in [
          'measures',
          'requests',
          'treatments',
          'reminders',
          'documents',
          'faq',
          'faqPrepared',
          'questions',
          'reminderEvents',
        ]) {
          final value = decoded[key];
          if (value != null &&
              (value is! List || value.any((e) => e is! Map))) {
            throw const FormatException();
          }
        }
        validated = decoded;
      } on FormatException {
        throw StateError(
          'Les données locales sont illisibles. Aucun contenu n’a été effacé.',
        );
      }
    }
    // Validate before copying or removing the only legacy copy.
    if (legacy != null) {
      if (secureRaw == null) {
        await _secure.write(key: 'medisuivi.secure.v2', value: legacy);
      }
      await _prefs!.remove('medisuivi.local.v1');
    }
    data = validated;
  }

  List<Map<String, dynamic>> list(String key) => (data[key] as List? ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  Future<void> _update(Map<String, dynamic> Function() change) async {
    final previous = _pendingWrite;
    final completion = Completer<void>();
    _pendingWrite = completion.future;
    try {
      if (previous != null) await previous;
      var next = change();
      for (final entry in dossierDeclarations.entries) {
        if ((next[entry.key] as List? ?? []).isNotEmpty) {
          next[entry.value.key] = false;
        }
      }
      if (supportedDiseases.any(
        (d) => next['selection:/diseases:$d'] == true,
      )) {
        next['noKnownDiseases'] = false;
      }
      var savedOnServer = false;
      if (!isDemo && role == 'patient' && data['dossierRevision'] != null) {
        final changes = PatientDossier.changes(data, next);
        if (changes.length > 1) {
          final remote = await AuthService.instance.dossier(changes: changes);
          next = PatientDossier.merge(next, remote);
          // Retain the acknowledged revision even if the local cache write fails.
          data = next;
          savedOnServer = true;
        }
      }
      try {
        await _secure.write(key: _storageKey, value: jsonEncode(next));
        data = next;
      } catch (_) {
        // Retrying a committed server save after a cache failure could create
        // duplicate history. Keep the acknowledged data and report success.
        if (!savedOnServer) rethrow;
      } finally {
        notifyListeners();
      }
    } finally {
      completion.complete();
      if (identical(_pendingWrite, completion.future)) _pendingWrite = null;
    }
  }

  Future<void> set(String key, dynamic value) =>
      _update(() => {...data, key: value});

  Future<void> savePatientProfile(Map<String, dynamic> profile) => _update(
    () => {
      ...data,
      'patientProfile': {...?data['patientProfile'] as Map?, ...profile},
      'patientName': profile['Nom complet'],
    },
  );

  Future<void> add(String key, Map<String, dynamic> value) => _update(
    () => {
      ...data,
      key: [...list(key), value],
      if (key == 'record:Allergies') 'noKnownAllergies': false,
    },
  );

  /// Read and modify the latest collection inside the serialized write queue.
  Future<void> editList(
    String key,
    List<Map<String, dynamic>> Function(List<Map<String, dynamic>>) change,
  ) => _update(() => {...data, key: change(list(key))});
}

String homeFor(String route) => route.startsWith('/doctor/')
    ? '/doctor/requests'
    : route.startsWith('/moderator/')
    ? '/moderator/queue'
    : route.startsWith('/patient/')
    ? '/patient/home'
    : '/role';

void goHome(BuildContext context, String route) {
  final home = homeFor(route);
  if (ModalRoute.of(context)?.settings.name == home) return;
  Navigator.of(context)
      .pushNamedAndRemoveUntil(home, (r) => r.settings.name == '/role');
}
