import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/core/privacy_notice.dart';

void main() {
  final store = AppStore.instance;
  late List<http.Request> requests;
  var fail = false;
  var current = false;
  var shared = 2;
  http.Response json(dynamic data, [int status = 200]) => http.Response(
    jsonEncode(data),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.role = 'patient';
    requests = [];
    fail = false;
    current = false;
    shared = 2;
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        requests.add(request);
        if (fail) return json({'detail': 'Service indisponible.'}, 503);
        if (request.url.path.endsWith('/privacy/')) {
          if (request.method == 'POST') {
            current = true;
            return json({'id': 1});
          }
          return json({
            'account': {
              'id': 1,
              'email': 'patient@example.test',
              'privacy_notice_version': current ? privacyNoticeVersion : '',
              'privacy_notice_accepted_at': current
                  ? '2026-11-17T10:00:00Z'
                  : null,
            },
            'current_notice_version': privacyNoticeVersion,
            'shared_questions': shared,
            'question_count': 3,
          });
        }
        if (request.url.path.endsWith('/revoke-sharing/')) {
          shared = 0;
          return json({'revoked': 2});
        }
        if (request.url.path.endsWith('/delete-account/')) {
          return json({
            'deleted_at': '2026-11-17T10:00:00Z',
            'purge_after': '2030-11-17T10:00:00Z',
          });
        }
        if (request.url.path.endsWith('/change-password/')) {
          return json({'detail': 'Mot de passe modifié.'});
        }
        return json({'results': [], 'next': null});
      }),
    );
    await AuthService.instance.clear();
    AuthService.instance.user = {
      'id': 1,
      'email': 'patient@example.test',
      'role': 'patient',
    };
  });
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/patient/privacy'),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Privacy shows real data, renews notice and revokes only after confirmation',
    (tester) async {
      await open(tester);
      expect(find.text('Compte : patient@example.test'), findsOneWidget);
      expect(find.text('Dr A. El Mansouri'), findsNothing);
      expect(
        find.textContaining('Demandes actuellement partagées : 2'),
        findsOneWidget,
      );
      await tap(tester, find.byKey(const ValueKey('renew-privacy-acceptance')));
      await tap(tester, find.text('Enregistrer mon accord'));
      expect(current, true);
      expect(
        find.byKey(const ValueKey('renew-privacy-acceptance')),
        findsNothing,
      );
      final agreement = requests.firstWhere((r) => r.method == 'POST');
      expect(jsonDecode(agreement.body), {
        'accepted': true,
        'version': privacyNoticeVersion,
      });
      await tap(tester, find.text('Révoquer tous mes partages'));
      await tap(tester, find.text('Annuler'));
      expect(shared, 2);
      await tap(tester, find.text('Révoquer tous mes partages'));
      await tap(tester, find.text('Révoquer'));
      expect(shared, 0);
      expect(find.text('Révoquer tous mes partages'), findsNothing);
    },
  );
  testWidgets(
    'A failed privacy refresh hides previous account data and offers retry',
    (tester) async {
      await open(tester);
      fail = true;
      await tap(tester, find.text('Actualiser'));
      expect(find.text('Compte : patient@example.test'), findsNothing);
      expect(find.text('Supprimer mon compte'), findsNothing);
      expect(find.textContaining('Service indisponible'), findsOneWidget);
      fail = false;
      await tap(tester, find.text('Actualiser'));
      expect(find.text('Compte : patient@example.test'), findsOneWidget);
    },
  );
  testWidgets(
    'Closing requires password and explicit confirmation and clears local account',
    (tester) async {
      await store.set('patientName', 'Private cached patient');
      await open(tester);
      await tap(tester, find.text('Supprimer mon compte'));
      await tap(tester, find.text('Supprimer mon compte').last);
      expect(
        requests.where((r) => r.url.path.endsWith('/delete-account/')),
        isEmpty,
      );
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Original-password-123!',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'SUPPRIMER');
      await tap(tester, find.text('Supprimer mon compte').last);
      final request = requests.singleWhere(
        (r) => r.url.path.endsWith('/delete-account/'),
      );
      expect(jsonDecode(request.body)['confirmation'], 'SUPPRIMER');
      expect(store.role, isNull);
      expect(store.data.containsKey('patientName'), false);
      expect(AuthService.instance.user, isNull);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Bienvenue'), findsOneWidget);
    },
  );
  testWidgets(
    'Password change validates matching fields and signs out after success',
    (tester) async {
      await open(tester);
      await tap(tester, find.text('Changer mon mot de passe'));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Original-password-123!',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'New-password-123!',
      );
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'Different-password',
      );
      await tap(tester, find.text('Modifier le mot de passe'));
      expect(
        requests.where((r) => r.url.path.endsWith('/change-password/')),
        isEmpty,
      );
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'New-password-123!',
      );
      await tap(tester, find.text('Modifier le mot de passe'));
      expect(
        requests.where((r) => r.url.path.endsWith('/change-password/')),
        hasLength(1),
      );
      expect(store.role, isNull);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Connexion patient'), findsOneWidget);
    },
  );
  testWidgets(
    'History editing preserves server identity and deletion requires confirmation',
    (tester) async {
      AuthService.instance.user = null;
      await store.add('record:Antécédents médicaux', {
        'text': 'Ancien antécédent',
        'serverHistoryId': 7,
        'serverHistory': {
          'id': 7,
          'kind': 'history',
          'label': 'Ancien antécédent',
          'note': 'Ancien antécédent',
        },
      });
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/history-allergies'),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Modifier'));
      await tester.enterText(find.byType(TextFormField), 'Antécédent corrigé');
      await tap(tester, find.text('Enregistrer'));
      final entry = store.list('record:Antécédents médicaux').single;
      expect(entry['serverHistoryId'], 7);
      expect(entry['serverHistory']['note'], 'Antécédent corrigé');
      await tap(tester, find.byTooltip('Supprimer'));
      await tap(tester, find.text('Annuler'));
      expect(store.list('record:Antécédents médicaux'), hasLength(1));
      await tap(tester, find.byTooltip('Supprimer'));
      await tap(tester, find.text('Supprimer'));
      expect(store.list('record:Antécédents médicaux'), isEmpty);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('noMedicalHistory')),
            )
            .onChanged,
        isNotNull,
      );
    },
  );
  testWidgets(
    'Deleting a dossier document needs confirmation and removes only that document',
    (tester) async {
      AuthService.instance.user = null;
      await store.add('documents', {
        'text': 'document-a.pdf',
        'date': '2026-11-17',
      });
      await store.add('documents', {
        'text': 'document-b.pdf',
        'date': '2026-11-16',
      });
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient/documents'),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Supprimer').first);
      await tap(tester, find.text('Annuler'));
      expect(store.list('documents'), hasLength(2));
      await tap(tester, find.byTooltip('Supprimer').first);
      await tap(tester, find.text('Supprimer'));
      expect(store.list('documents'), hasLength(1));
      expect(store.list('documents').single['text'], 'document-b.pdf');
    },
  );
  for (final language in ['fr', 'ar']) {
    testWidgets(
      'Privacy and account dialogs fit a small screen with large text: $language',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await store.set('language', language);
        await open(tester);
        expect(tester.takeException(), isNull);
        await tap(
          tester,
          find.text(language == 'ar' ? 'حذف حسابي' : 'Supprimer mon compte'),
        );
        expect(tester.takeException(), isNull);
        await tap(tester, find.text(language == 'ar' ? 'إلغاء' : 'Annuler'));
        await tap(
          tester,
          find.text(
            language == 'ar' ? 'تغيير كلمة المرور' : 'Changer mon mot de passe',
          ),
        );
        expect(tester.takeException(), isNull);
        await tap(tester, find.text(language == 'ar' ? 'إلغاء' : 'Annuler'));
        expect(requests.where((r) => r.method == 'POST'), isEmpty);
      },
    );
  }
}
