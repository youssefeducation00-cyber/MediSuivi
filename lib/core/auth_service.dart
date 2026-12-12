import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_configuration.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.fr, this.ar, [this.status]);
  final String fr, ar;
  final int? status;
  @override
  String toString() => 'AuthFailure(${status ?? "network"}): $fr';
}

/// Authenticated API client. Tokens remain private to this service.
class AuthService {
  AuthService({
    http.Client? client,
    String? baseUrl,
    FlutterSecureStorage? storage,
  }) : _client = client ?? http.Client(),
       _storage = storage ?? const FlutterSecureStorage(),
       baseUrl = baseUrl ?? configuredUrl;

  static AuthService instance = AuthService();
  static const _apiOverride = String.fromEnvironment('API_BASE_URL');
  static bool _androidEmulator = true;

  static Future<void> configureLocalAndroid() async {
    if (!kDebugMode ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        _apiOverride.isNotEmpty) {
      return;
    }
    const channel = MethodChannel('medisuivi/android_device');
    _androidEmulator = await channel.invokeMethod<bool>('isEmulator') ?? true;
  }

  static const demoMode = bool.fromEnvironment(
    'DEMO_MODE',
    defaultValue: false,
  );
  static String get configuredUrl => resolveApiUrl(
    override: _apiOverride,
    web: kIsWeb,
    release: kReleaseMode,
    android: defaultTargetPlatform == TargetPlatform.android,
    androidEmulator: _androidEmulator,
    page: Uri.base,
  );
  static const storageKey = 'medisuivi.auth.v1';
  String get tokenKey => '$storageKey:${Uri.encodeComponent(baseUrl)}';
  final http.Client _client;
  final FlutterSecureStorage _storage;
  final String baseUrl;
  Map<String, dynamic>? user;
  String? _access, _refresh;
  int? challengeId;
  String? challengeEmail;
  bool professionalSignup = false;
  // Kept only in memory until email verification, never persisted.
  String? _signupPassword;
  (int, Future<void>)? _refreshing;
  Future<void> _storageQueue = Future.value();
  int _generation = 0;
  Future<void> _persist(Map<String, String>? tokens, int generation) {
    final operation = _storageQueue.then((_) async {
      if (generation != _generation) return;
      if (tokens == null) {
        await _storage.delete(key: tokenKey);
      } else {
        await _storage.write(key: tokenKey, value: jsonEncode(tokens));
      }
    });
    _storageQueue = operation.then<void>((_) {}, onError: (Object _) {});
    return operation;
  }

  String? get role => switch (user?['role']) {
    'patient' => 'patient',
    'specialist' => 'doctor',
    'moderator' => 'moderator',
    _ => null,
  };

  static String verificationCode(String value) {
    final normalized = String.fromCharCodes(
      value.trim().runes.map(
        (rune) => rune >= 0x0660 && rune <= 0x0669
            ? rune - 0x0660 + 48
            : rune >= 0x06f0 && rune <= 0x06f9
            ? rune - 0x06f0 + 48
            : rune,
      ),
    );
    if (!RegExp(r'^[0-9]{6}$').hasMatch(normalized)) {
      throw const AuthFailure(
        'Saisissez un code à six chiffres.',
        'أدخل رمزاً مكوناً من ستة أرقام.',
      );
    }
    return normalized;
  }

  Future<Map<String, dynamic>> request(
    String path, {
    Map<String, dynamic>? body,
    String? access,
    String method = 'POST',
    bool apiRoot = false,
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final root = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/');
    if (!validApiRoot(root, release: kReleaseMode)) {
      throw const AuthFailure(
        'Adresse API invalide. HTTPS est requis en production.',
        'عنوان الخادم غير صالح. يلزم HTTPS في النسخة المنشورة.',
      );
    }
    try {
      final headers = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (access != null) 'Authorization': 'Bearer $access',
      };
      final uri = root
          .resolve(apiRoot ? '$path/' : 'auth/$path/')
          .replace(queryParameters: query);
      final response =
          await (body == null
                  ? _client.get(uri, headers: headers)
                  : method == 'PATCH'
                  ? _client.patch(uri, headers: headers, body: jsonEncode(body))
                  : _client.post(uri, headers: headers, body: jsonEncode(body)))
              .timeout(timeout);
      dynamic decoded;
      try {
        decoded = response.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        final status = response.statusCode;
        throw AuthFailure(
          status >= 500
              ? 'Erreur du serveur ($status). Réessayez dans quelques instants.'
              : status == 401
              ? 'Votre session a expiré. Reconnectez-vous.'
              : status == 403
              ? 'Accès refusé par le serveur.'
              : status == 404
              ? 'Service introuvable. Vérifiez l’adresse API.'
              : status == 429
              ? 'Trop de tentatives. Patientez avant de réessayer.'
              : 'Réponse inattendue du serveur. Vérifiez l’adresse API puis réessayez.',
          status >= 500
              ? 'خطأ في الخادم ($status). حاول مجدداً بعد قليل.'
              : status == 401
              ? 'انتهت الجلسة. أعد تسجيل الدخول.'
              : status == 429
              ? 'محاولات كثيرة. انتظر ثم أعد المحاولة.'
              : 'تعذر إتمام الطلب. تحقق من عنوان الخادم ثم أعد المحاولة.',
          status,
        );
      }
      if (response.statusCode >= 400) {
        final messages = <String>[];
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final value = entry.value;
            if (value is List) {
              messages.add('${entry.key} : ${value.join(' ')}');
            } else if (value is String) {
              messages.add(value);
            }
          }
        } else if (decoded is List) {
          messages.addAll(decoded.whereType<String>());
        }
        throw AuthFailure(
          response.statusCode >= 500
              ? 'Service indisponible. Réessayez plus tard.'
              : messages.isEmpty
              ? 'Vérifiez vos informations puis réessayez.'
              : messages.join('\n'),
          response.statusCode == 429
              ? 'محاولات كثيرة. انتظر ثم أعد المحاولة.'
              : response.statusCode >= 500
              ? 'الخدمة غير متاحة. حاول لاحقاً.'
              : 'تعذر إتمام الطلب. تحقق من المعلومات أو الرمز وحالة تفعيل الحساب.',
          response.statusCode,
        );
      }
      if (decoded is List) return {'results': decoded};
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException();
      }
      return decoded;
    } on AuthFailure {
      rethrow;
    } on TimeoutException {
      throw const AuthFailure(
        'Le serveur ne répond pas. Réessayez.',
        'الخادم لا يستجيب. أعد المحاولة.',
      );
    } on http.ClientException {
      throw const AuthFailure(
        'Connexion au serveur impossible. Vérifiez le réseau et l’adresse API.',
        'تعذر الاتصال بالخادم. تحقق من الشبكة وعنوان الخادم.',
      );
    } on FormatException {
      throw const AuthFailure(
        'Réponse du serveur invalide.',
        'رد الخادم غير صالح.',
      );
    }
  }

  Future<void> register(
    Map<String, dynamic> values, {
    bool professional = false,
  }) async {
    final result = await request(
      professional ? 'professional-register' : 'register',
      body: values,
    );
    challengeId = result['challenge_id'] as int;
    challengeEmail = values['email'] as String;
    professionalSignup = professional;
    _signupPassword = professional ? null : values['password'] as String;
  }

  Future<bool> completeSignupLogin() async {
    final password = _signupPassword;
    _signupPassword = null;
    if (password == null || challengeEmail == null) return false;
    return login(challengeEmail!, password, professional: false);
  }

  Future<void> verify(String code, {bool mfa = false}) async {
    if (challengeId == null) {
      throw const AuthFailure(
        'Recommencez l’inscription ou la connexion pour recevoir un code.',
        'ابدأ التسجيل أو تسجيل الدخول من جديد للحصول على رمز.',
      );
    }
    final generation = _generation;
    final result = await request(
      mfa ? 'mfa/verify' : 'verify',
      body: {'challenge_id': challengeId, 'code': verificationCode(code)},
    );
    _requireCurrentSession(generation);
    if (mfa) await _accept(result);
    challengeId = null;
  }

  Future<void> resend() async {
    if (challengeEmail == null) {
      throw const AuthFailure(
        'Renseignez d’abord votre email.',
        'أدخل بريدك الإلكتروني أولاً.',
      );
    }
    final result = await request(
      'resend-code',
      body: {'email': challengeEmail},
    );
    challengeId = result['challenge_id'] as int?;
  }

  Future<bool> login(
    String email,
    String password, {
    required bool professional,
  }) async {
    final generation = ++_generation;
    final result = await request(
      'login',
      body: {'email': email, 'password': password},
    );
    if (generation != _generation) return false;
    if (result['mfa_required'] == true) {
      if (!professional) {
        throw const AuthFailure(
          'Utilisez l’accès professionnel.',
          'استخدم الدخول المهني.',
        );
      }
      challengeId = result['challenge_id'] as int;
      return false;
    }
    await _accept(result, professional: professional);
    return true;
  }

  Future<void> _accept(
    Map<String, dynamic> tokens, {
    bool? professional,
  }) async {
    final generation = _generation;
    final access = tokens['access'] as String;
    final refresh = tokens['refresh'] as String;
    final profile = await request('me', access: access);
    if (!['patient', 'specialist', 'moderator'].contains(profile['role']) ||
        (professional != null &&
            professional != (profile['role'] != 'patient'))) {
      throw const AuthFailure(
        'Utilisez l’espace correspondant à votre compte.',
        'استخدم الفضاء المناسب لحسابك.',
      );
    }
    _requireCurrentSession(generation);
    final session = ++_generation;
    user = null;
    _access = _refresh = null;
    await _persist({'access': access, 'refresh': refresh}, session);
    _requireCurrentSession(session);
    _access = access;
    _refresh = refresh;
    user = profile;
  }

  Future<void> refresh() async {
    final pending = _refreshing;
    if (pending != null && pending.$1 == _generation) return pending.$2;
    final operation = _rotate();
    _refreshing = (_generation, operation);
    try {
      await operation;
    } finally {
      if (_refreshing?.$2 == operation) _refreshing = null;
    }
  }

  Future<void> _rotate() async {
    final generation = _generation;
    final token = _refresh;
    if (token == null) {
      throw const AuthFailure('Reconnectez-vous.', 'سجل الدخول من جديد.', 401);
    }
    final result = await request('refresh', body: {'refresh': token});
    if (generation != _generation) return;
    final access = result['access'] as String;
    final refresh = result['refresh'] as String;
    await _persist({'access': access, 'refresh': refresh}, generation);
    if (generation != _generation) return;
    _access = access;
    _refresh = refresh;
  }

  void _requireCurrentSession(int generation) {
    if (generation != _generation) {
      throw const AuthFailure(
        'La session a changé. Reconnectez-vous.',
        'تغيرت الجلسة. سجل الدخول من جديد.',
      );
    }
  }

  Future<void> _refreshAfterUnauthorized(int generation, String? access) async {
    _requireCurrentSession(generation);
    if (access == _access) await refresh();
    _requireCurrentSession(generation);
  }

  Future<Map<String, dynamic>> dossier({Map<String, dynamic>? changes}) async {
    return api('dossier', body: changes, method: 'PATCH');
  }

  Future<Map<String, dynamic>> api(
    String path, {
    Map<String, dynamic>? body,
    String method = 'POST',
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final generation = _generation;
    if (user == null || role == null) {
      throw const AuthFailure(
        'Connectez-vous à votre compte.',
        'سجل الدخول إلى حسابك.',
      );
    }
    final access = _access;
    Future<Map<String, dynamic>> send(String? token) => request(
      path,
      body: body,
      access: token,
      method: method,
      apiRoot: true,
      query: query,
      timeout: timeout,
    );
    Map<String, dynamic> result;
    try {
      result = await send(access);
    } on AuthFailure catch (error) {
      if (error.status != 401) rethrow;
      await _refreshAfterUnauthorized(generation, access);
      result = await send(_access);
    }
    _requireCurrentSession(generation);
    return result;
  }

  Future<List<Map<String, dynamic>>> apiList(
    String path, {
    Map<String, String>? query,
  }) async {
    final generation = _generation;
    final rows = <Map<String, dynamic>>[];
    for (var page = 1; page <= 500; page++) {
      final response = await api(path, query: {...?query, 'page': '$page'});
      _requireCurrentSession(generation);
      final items = response['results'];
      if (items is! List || items.any((row) => row is! Map<String, dynamic>)) {
        throw const AuthFailure(
          'Liste du serveur invalide.',
          'قائمة الخادم غير صالحة.',
        );
      }
      rows.addAll(items.cast<Map<String, dynamic>>());
      if (response['next'] == null) return rows;
    }
    throw const AuthFailure(
      'Trop de résultats. Affinez les filtres.',
      'نتائج كثيرة جدا. حدد المرشحات.',
    );
  }

  Future<Uint8List> apiDownload(String path) async {
    final generation = _generation;
    if (user == null) throw const AuthFailure('Connectez-vous.', 'سجل الدخول.');
    final root = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/');
    if (root.scheme != 'https' && (kReleaseMode || root.scheme != 'http')) {
      throw const AuthFailure(
        'Adresse API invalide.',
        'عنوان الخادم غير صالح.',
      );
    }
    try {
      final access = _access;
      var response = await _client
          .get(
            root.resolve('$path/'),
            headers: {'Authorization': 'Bearer $access'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 401) {
        await _refreshAfterUnauthorized(generation, access);
        response = await _client
            .get(
              root.resolve('$path/'),
              headers: {'Authorization': 'Bearer $_access'},
            )
            .timeout(const Duration(seconds: 20));
      }
      _requireCurrentSession(generation);
      if (response.statusCode != 200) {
        throw AuthFailure(
          'Document inaccessible. Le consentement ou l’affectation a peut-être changé.',
          'الوثيقة غير متاحة. ربما تغيرت الموافقة أو تعيين الطبيب.',
          response.statusCode,
        );
      }
      return response.bodyBytes;
    } on AuthFailure {
      rethrow;
    } on Exception {
      throw const AuthFailure(
        'Téléchargement impossible. Réessayez.',
        'تعذر التنزيل. حاول مجددا.',
      );
    }
  }

  Future<Map<String, dynamic>> me() async {
    try {
      return await request('me', access: _access);
    } on AuthFailure catch (error) {
      if (error.status != 401) rethrow;
      await refresh();
      return request('me', access: _access);
    }
  }

  Future<void> restore() async {
    if (demoMode) return;
    final raw = await _storage.read(key: tokenKey);
    if (raw == null) return;
    try {
      final saved = jsonDecode(raw) as Map;
      _access = saved['access'] as String;
      _refresh = saved['refresh'] as String;
      user = await me();
      if (role == null) throw const FormatException();
    } on AuthFailure catch (error) {
      user = null;
      if (error.status == 401 || error.status == 403) await clear();
      // Network failure keeps stored credentials, but grants no access offline.
    } on FormatException {
      await clear();
    } on TypeError {
      await clear();
    }
  }

  Future<void> logout() async {
    final access = _access;
    final refresh = _refresh;
    await clear();
    if (refresh == null) return;
    try {
      await request('logout', body: {'refresh': refresh}, access: access);
    } on AuthFailure catch (error) {
      if (error.status != 401) rethrow;
      final rotated = await request('refresh', body: {'refresh': refresh});
      await request(
        'logout',
        body: {'refresh': rotated['refresh']},
        access: rotated['access'] as String,
      );
    }
  }

  Future<void> clear() async {
    ++_generation;
    user = null;
    _access = _refresh = null;
    challengeId = null;
    challengeEmail = null;
    _signupPassword = null;
    await _persist(null, _generation);
  }
}
