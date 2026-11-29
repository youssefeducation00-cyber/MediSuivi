import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';

http.Response reply(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
Map<String, dynamic> profile([String role = 'patient', int id = 1]) => {
  'id': id,
  'email': 'user@example.test',
  'role': role,
  'language': 'fr',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  const secure = FlutterSecureStorage();
  AuthService service(FutureOr<http.Response> Function(http.Request) handle) {
    final dossiers = <int, Map<String, dynamic>>{};
    return AuthService.instance = AuthService(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/dossier/')) {
          final id = AuthService.instance.user!['id'] as int;
          final dossier = dossiers.putIfAbsent(
            id,
            () => {
              'revision': 0,
              'profile': <String, dynamic>{},
              'diseases': <String>[],
              'history': <Map<String, dynamic>>[],
            },
          );
          if (request.method == 'PATCH') {
            final changes = jsonDecode(request.body) as Map;
            for (final key in ['profile', 'diseases', 'history']) {
              if (changes.containsKey(key)) dossier[key] = changes[key];
            }
            dossier['revision'] = (dossier['revision'] as int) + 1;
          }
          return reply(dossier);
        }
        return await handle(request);
      }),
      baseUrl: 'http://localhost:8000/api/v1/',
    );
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    AuthService.instance = AuthService(
      client: MockClient((_) async => reply({}, 503)),
    );
    await store.signOut();
    await store.load();
  });
  tearDown(() async {
    // Replace the test-owned service outside the widget fake async zone.
    AuthService.instance = AuthService(
      client: MockClient((_) async => reply({})),
    );
    await store.signOut();
  });

  for (final status in [200, 400, 401, 403, 404, 429, 500, 502, 503]) {
    test(
      'HTML response preserves HTTP status $status and never exposes server body',
      () async {
        final auth = AuthService(
          client: MockClient((request) async {
            expect(request.headers['Accept'], 'application/json');
            return http.Response(
              '<html>private-server-trace</html>',
              status,
              headers: {'content-type': 'text/html'},
            );
          }),
        );
        await expectLater(
          auth.request('register', body: {}),
          throwsA(
            isA<AuthFailure>()
                .having((e) => e.status, 'HTTP status', status)
                .having(
                  (e) => e.fr.contains('private-server-trace'),
                  'No internal trace',
                  false,
                )
                .having(
                  (e) => status < 500 || e.fr.contains('Erreur du serveur'),
                  'Server failure is explicit',
                  true,
                ),
          ),
        );
      },
    );
  }

  test(
    'An HTML 401 still refreshes authentication once and retries the API',
    () async {
      var expired = false;
      var rotations = 0;
      final auth = service((request) {
        if (request.url.path.endsWith('/login/')) {
          return reply({'access': 'old', 'refresh': 'r1'});
        }
        if (request.url.path.endsWith('/refresh/')) {
          rotations++;
          return reply({'access': 'new', 'refresh': 'r2'});
        }
        if (expired && request.headers['Authorization'] == 'Bearer old') {
          return http.Response('<html>expired</html>', 401);
        }
        return reply(profile());
      });
      await auth.login('user@example.test', 'password', professional: false);
      expired = true;
      expect((await auth.api('auth/me'))['email'], 'user@example.test');
      expect(rotations, 1);
    },
  );

  test('Codes français et arabes : six chiffres, aucun essai serveur pour un format invalide', () {
    expect(AuthService.verificationCode('١٢٣٤٥٦'), '123456');
    expect(AuthService.verificationCode('۱۲۳۴۵۶'), '123456');
    expect(AuthService.verificationCode(' 012345 '), '012345');
    expect(
      () => AuthService.verificationCode('1234'),
      throwsA(isA<AuthFailure>()),
    );
  });

  test('A delayed 401 reuses the token rotated by another request', () async {
    final delayed = Completer<http.Response>();
    final started = Completer<void>();
    var rotations = 0;
    final auth = service((request) {
      if (request.url.path.endsWith('/login/')) {
        return reply({'access': 'old', 'refresh': 'r1'});
      }
      if (request.url.path.endsWith('/refresh/')) {
        rotations++;
        return reply({'access': 'new', 'refresh': 'r2'});
      }
      if (request.url.path.endsWith('/questions/') &&
          request.headers['Authorization'] == 'Bearer old') {
        if (request.url.queryParameters['slow'] == 'true') {
          started.complete();
          return delayed.future;
        }
        return reply({}, 401);
      }
      return reply(profile());
    });
    await auth.login('user@example.test', 'password', professional: false);
    final slow = auth.api('questions', query: {'slow': 'true'});
    await started.future;
    await auth.api('questions');
    delayed.complete(reply({}, 401));
    expect(await slow, profile());
    expect(rotations, 1);
  });

  test(
    'A list started during login keeps the previous account isolated',
    () async {
      final secondLogin = Completer<http.Response>();
      final firstPage = Completer<http.Response>();
      final pageStarted = Completer<void>();
      final pages = <String?>[];
      final auth = service((request) {
        if (request.url.path.endsWith('/login/')) {
          return request.body.contains('second@example.test')
              ? secondLogin.future
              : reply({'access': 'first', 'refresh': 'r1'});
        }
        if (request.url.path.endsWith('/questions/')) {
          pages.add(request.headers['Authorization']);
          pageStarted.complete();
          return firstPage.future;
        }
        return reply(
          profile(
            'patient',
            request.headers['Authorization'] == 'Bearer second' ? 2 : 1,
          ),
        );
      });
      await auth.login('user@example.test', 'password', professional: false);
      final login = auth.login(
        'second@example.test',
        'password',
        professional: false,
      );
      final list = auth.apiList('questions');
      final rejected = expectLater(list, throwsA(isA<AuthFailure>()));
      await pageStarted.future;
      secondLogin.complete(reply({'access': 'second', 'refresh': 'r2'}));
      expect(await login, isTrue);
      firstPage.complete(
        reply({
          'results': [
            {'id': 1},
          ],
          'next': 'page-2',
        }),
      );
      await rejected;
      expect(pages, ['Bearer first']);
      expect(auth.user?['id'], 2);
    },
  );

  test('Inscription et code utilisent les contrats Django sans stocker de mot de passe', () async {
    final calls = <http.Request>[];
    final auth = service((request) {
      calls.add(request);
      return reply(
        request.url.path.endsWith('/register/')
            ? {'id': 4, 'challenge_id': 12}
            : {'detail': 'Email vérifié.'},
        request.url.path.endsWith('/register/') ? 201 : 200,
      );
    });
    await auth.register({
      'email': 'user@example.test',
      'password': '  Secret123!  ',
      'language': 'fr',
    });
    expect(auth.user, isNull);
    expect(auth.challengeId, 12);
    await auth.verify('123456');
    expect(jsonDecode(calls.last.body), {'challenge_id': 12, 'code': '123456'});
    expect(jsonDecode(calls.first.body)['password'], '  Secret123!  ');
    expect(await secure.read(key: auth.tokenKey), isNull);
  });

  test(
    'Connexion, stockage sécurisé et restauration vérifiée avec /me',
    () async {
      final client = MockClient(
        (request) async => reply(
          request.url.path.endsWith('/login/')
              ? {'access': 'access-1', 'refresh': 'refresh-1'}
              : profile(),
        ),
      );
      final auth = AuthService.instance = AuthService(
        client: client,
        baseUrl: 'http://localhost:8000/api/v1/',
      );
      await auth.login(
        'user@example.test',
        'Password123!',
        professional: false,
      );
      final saved = jsonDecode((await secure.read(key: auth.tokenKey))!);
      expect(saved, {'access': 'access-1', 'refresh': 'refresh-1'});
      final restored = AuthService(client: client, baseUrl: auth.baseUrl);
      await restored.restore();
      expect(restored.role, 'patient');
      final otherServer = AuthService(
        client: client,
        baseUrl: 'http://other.test/api/v1/',
      );
      await otherServer.restore();
      expect(otherServer.user, isNull);
    },
  );

  test(
    'Deux 401 simultanés ne consomment le refresh rotatif qu’une fois',
    () async {
      var rotations = 0;
      var expire = false;
      final auth = service((request) async {
        if (request.url.path.endsWith('/login/')) {
          return reply({'access': 'old', 'refresh': 'r1'});
        }
        if (request.url.path.endsWith('/refresh/')) {
          rotations++;
          expect(jsonDecode(request.body)['refresh'], 'r1');
          await Future<void>.delayed(const Duration(milliseconds: 5));
          return reply({'access': 'new', 'refresh': 'r2'});
        }
        if (expire && request.headers['Authorization'] == 'Bearer old') {
          return reply({'detail': 'expired'}, 401);
        }
        return reply(profile());
      });
      await auth.login('user@example.test', 'password', professional: false);
      expire = true;
      await Future.wait([auth.me(), auth.me()]);
      expect(rotations, 1);
      expect(
        jsonDecode((await secure.read(key: auth.tokenKey))!)['refresh'],
        'r2',
      );
    },
  );

  test('MFA modérateur : aucun accès avant validation du code', () async {
    final auth = service((request) {
      if (request.url.path.endsWith('/login/')) {
        return reply({'mfa_required': true, 'challenge_id': 9});
      }
      if (request.url.path.endsWith('/mfa/verify/')) {
        expect(jsonDecode(request.body), {'challenge_id': 9, 'code': '123456'});
        return reply({'access': 'mfa', 'refresh': 'refresh'});
      }
      return reply(profile('moderator'));
    });
    expect(
      await auth.login('mod@example.test', 'password', professional: true),
      isFalse,
    );
    expect(auth.user, isNull);
    await auth.verify('123456', mfa: true);
    expect(auth.role, 'moderator');
  });

  test(
    'Le rôle serveur refuse un patient dans l’espace professionnel',
    () async {
      final auth = service(
        (request) => reply(
          request.url.path.endsWith('/login/')
              ? {'access': 'a', 'refresh': 'r'}
              : profile(),
        ),
      );
      await expectLater(
        auth.login('user@example.test', 'password', professional: true),
        throwsA(isA<AuthFailure>()),
      );
      expect(auth.user, isNull);
      expect(await secure.read(key: auth.tokenKey), isNull);
    },
  );

  test(
    'Une session refusée au démarrage est supprimée, sans accès hors ligne',
    () async {
      final auth = service((_) => reply({'detail': 'invalid'}, 401));
      await secure.write(
        key: auth.tokenKey,
        value: jsonEncode({'access': 'a', 'refresh': 'r'}),
      );
      await auth.restore();
      expect(auth.role, isNull);
      expect(await secure.read(key: auth.tokenKey), isNull);
    },
  );

  test('Déconnexion hors ligne efface les jetons locaux', () async {
    var offline = false;
    final auth = service((request) {
      if (offline) throw http.ClientException('offline');
      return reply(
        request.url.path.endsWith('/login/')
            ? {'access': 'a', 'refresh': 'r'}
            : profile(),
      );
    });
    await auth.login('user@example.test', 'password', professional: false);
    offline = true;
    await expectLater(auth.logout(), throwsA(isA<AuthFailure>()));
    expect(auth.user, isNull);
    expect(await secure.read(key: auth.tokenKey), isNull);
  });

  test(
    'Un refresh terminé après effacement ne rétablit pas la session',
    () async {
      final response = Completer<http.Response>();
      final auth = service((request) {
        if (request.url.path.endsWith('/refresh/')) return response.future;
        return reply(
          request.url.path.endsWith('/login/')
              ? {'access': 'a', 'refresh': 'r'}
              : profile(),
        );
      });
      await auth.login('user@example.test', 'password', professional: false);
      final refreshing = auth.refresh();
      await auth.clear();
      response.complete(reply({'access': 'new', 'refresh': 'new-r'}));
      await refreshing;
      expect(auth.user, isNull);
      expect(await secure.read(key: auth.tokenKey), isNull);
    },
  );

  test(
    'Comptes réels séparés entre eux et de la démonstration locale',
    () async {
      await store.add('measures', {'value': 99});
      final auth = service((_) => reply({}));
      auth.user = profile('patient', 1);
      await store.enterAccount();
      expect(store.list('measures'), isEmpty);
      await store.add('measures', {'value': 1});
      await store.signOut();
      auth.user = profile('patient', 2);
      await store.enterAccount();
      expect(store.list('measures'), isEmpty);
      await store.signOut();
      auth.user = profile('patient', 1);
      await store.enterAccount();
      expect(store.list('measures').single['value'], 1);
      await store.signOut();
      await store.set('language', 'ar');
      await store.load();
      expect(store.list('measures').single['value'], 99);
    },
  );

  testWidgets('Connexion refusée : erreur visible, aucun rôle attribué', (
    tester,
  ) async {
    service((_) => reply({'detail': 'Identifiants invalides.'}, 401));
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/patient-login'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'user@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'wrong');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Identifiants invalides.'), findsOneWidget);
    final errorText = tester.widget<Text>(find.text('Identifiants invalides.'));
    final errorContext = tester.element(find.text('Identifiants invalides.'));
    expect(errorText.style?.color, Theme.of(errorContext).colorScheme.error);
    expect(store.role, isNull);
    await tester.enterText(find.byType(TextField).at(1), 'corrected');
    await tester.pump();
    expect(find.byKey(const ValueKey('auth-error')), findsNothing);
  });

  testWidgets('Connexion réelle : accueil après validation serveur du compte', (
    tester,
  ) async {
    service(
      (request) => reply(
        request.url.path.endsWith('/login/')
            ? {'access': 'a', 'refresh': 'r'}
            : profile(),
      ),
    );
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/patient-login'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'user@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'password');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(store.role, 'patient');
    expect(find.text('Se connecter'), findsNothing);
    expect(tester.takeException(), isNull);
    expect(find.text('Bonjour Youssef'), findsNothing);
    await tester.tap(find.byTooltip('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(store.role, isNull);
    expect(find.text('Bienvenue'), findsOneWidget);
  });

  testWidgets('Confirmation différente : erreur rouge sans requête serveur', (
    tester,
  ) async {
    var calls = 0;
    service((_) {
      calls++;
      return reply({}, 500);
    });
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient-signup'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'new@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'Password123!');
    await tester.enterText(find.byType(TextField).at(2), 'Different123!');
    await tester.ensureVisible(
      find.byKey(const ValueKey('privacy-notice-accepted')),
    );
    await tester.tap(find.byKey(const ValueKey('privacy-notice-accepted')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continuer'));
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(
      find.text('Les mots de passe ne correspondent pas.'),
      findsOneWidget,
    );
    expect(calls, 0);
    expect(store.role, isNull);
  });

  testWidgets('Adresse déjà utilisée : erreur persistante dans le formulaire', (
    tester,
  ) async {
    service(
      (_) => reply({
        'email': ['Adresse déjà utilisée.'],
      }, 400),
    );
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient-signup'),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'used@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'Password123!');
    await tester.enterText(find.byType(TextField).at(2), 'Password123!');
    await tester.ensureVisible(
      find.byKey(const ValueKey('privacy-notice-accepted')),
    );
    await tester.tap(find.byKey(const ValueKey('privacy-notice-accepted')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continuer'));
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('email : Adresse déjà utilisée.'), findsOneWidget);
    expect(store.role, isNull);
  });

  testWidgets(
    'Inscription : vérification puis session réelle et dossier médical',
    (tester) async {
      final requests = <http.Request>[];
      service((request) {
        requests.add(request);
        if (request.url.path.endsWith('/login/')) {
          return reply({'access': 'a', 'refresh': 'r'});
        }
        if (request.url.path.endsWith('/me/')) return reply(profile());
        return reply(
          request.url.path.endsWith('/register/')
              ? {'id': 3, 'challenge_id': 7}
              : {'detail': 'Email vérifié.'},
        );
      });
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient-signup'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'new@example.test');
      await tester.enterText(find.byType(TextField).at(1), 'Password123!');
      await tester.enterText(find.byType(TextField).at(2), 'Password123!');
      await tester.ensureVisible(
        find.byKey(const ValueKey('privacy-notice-accepted')),
      );
      await tester.tap(find.byKey(const ValueKey('privacy-notice-accepted')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(find.text('Vérifiez votre compte'), findsOneWidget);
      expect(store.role, isNull);
      await tester.enterText(find.byType(TextField), '123456');
      await tester.ensureVisible(find.text('Vérifier'));
      await tester.tap(find.text('Vérifier'));
      await tester.pumpAndSettle();
      expect(find.text('Mes maladies'), findsOneWidget);
      expect(store.role, 'patient');
      expect(requests.any((r) => r.url.path.endsWith('/verify/')), isTrue);
      await tester.ensureVisible(find.byKey(const ValueKey('disease:Diabète')));
      await tester.tap(find.byKey(const ValueKey('disease:Diabète')));
      await tester.ensureVisible(find.text('Continuer'));
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(find.text('Mon dossier médical'), findsOneWidget);
      expect(find.text('Youssef Issam'), findsNothing);
      expect(store.data.values.toString().contains('Password123!'), isFalse);
    },
  );

  testWidgets(
    'Récupération : demande puis confirmation du nouveau mot de passe',
    (tester) async {
      final requests = <http.Request>[];
      service((request) {
        requests.add(request);
        return reply(
          request.url.path.endsWith('/password-reset/')
              ? {'challenge_id': 5}
              : {'detail': 'Mot de passe modifié.'},
        );
      });
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/password-reset'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'user@example.test');
      await tester.tap(find.text('Envoyer le code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(1), '654321');
      await tester.enterText(find.byType(TextField).at(2), 'NewPassword123!');
      await tester.ensureVisible(find.text('Modifier le mot de passe'));
      await tester.tap(find.text('Modifier le mot de passe'));
      await tester.pumpAndSettle();
      expect(find.text('Bienvenue'), findsOneWidget);
      expect(jsonDecode(requests.last.body), {
        'challenge_id': 5,
        'code': '654321',
        'password': 'NewPassword123!',
      });
    },
  );

  testWidgets('Reconnexion reprend le dossier dans le compte concerné', (
    tester,
  ) async {
    final auth = service(
      (request) => reply(
        request.url.path.endsWith('/login/')
            ? {'access': 'a', 'refresh': 'r'}
            : profile('patient', 41),
      ),
    );
    await auth.login('user@example.test', 'Password123!', professional: false);
    await store.enterAccount();
    await store.set('onboardingRoute', '/history-allergies');
    await store.signOut();
    await tester.pumpWidget(const MediSuiviApp(initialRoute: '/patient-login'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'user@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'Password123!');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Antécédents et allergies'), findsOneWidget);
    expect(store.role, 'patient');
  });
}
