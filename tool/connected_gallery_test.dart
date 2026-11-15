// ignore_for_file: invalid_use_of_visible_for_testing_member
// Isolated synthetic screenshots of the real connected screens, without network.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';

void main() {
  testWidgets(
    'Connected role screens remain readable in FR/AR and at 200 percent text',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
      final store = AppStore.instance;
      await store.load();
      for (final entry in {
        'Inter': 'assets/fonts/Inter.ttf',
        'NotoSansArabic': 'assets/fonts/NotoSansArabic.ttf',
        'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      }.entries) {
        await (FontLoader(
          entry.key,
        )..addFont(rootBundle.load(entry.value))).load();
      }
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      http.Response json(dynamic data) => http.Response(
        jsonEncode(data),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
      final now = DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 1))
          .toIso8601String();
      for (final size in [
        ('mobile', const Size(390, 844), 1.0),
        ('desktop', const Size(1440, 1000), 1.0),
        ('large', const Size(320, 860), 2.0),
      ]) {
        tester.view.physicalSize = size.$2;
        tester.platformDispatcher.textScaleFactorTestValue = size.$3;
        for (final lang in ['fr', 'ar']) {
          for (final scene in [
            ('patient', '/patient/request-status', false),
            ('patient', '/patient/validated-answer', true),
            ('patient', '/patient/ask', false),
            ('patient', '/patient/faq', false),
            ('patient', '/patient/notifications', false),
            ('moderator', '/moderator/queue', false),
            ('moderator', '/moderator/request', true),
            ('doctor', '/doctor/requests', false),
            ('doctor', '/doctor/request', true),
            ('doctor', '/doctor/faq-validation', false),
          ]) {
            store.role = scene.$1;
            store.data = {
              'language': lang,
              'dossierRevision': 3,
              'selection:/diseases:Diabète': true,
              'measures': [
                {
                  'disease': 'Diabète',
                  'value': 1.1,
                  'unit': 'g/L',
                  'date': now,
                },
              ],
              'documents': [
                {'text': 'Document fictif.pdf', 'fileBase64': 'JVBERi0xLjc='},
              ],
            };
            final q = {
              'id': 'fictive-request',
              'text': lang == 'ar'
                  ? 'سؤال اصطناعي للعرض فقط'
                  : 'Question fictive de démonstration',
              'disease': 1,
              'status': scene.$1 == 'patient'
                  ? 'answered'
                  : scene.$1 == 'doctor'
                  ? 'review'
                  : 'assigned',
              'revision': 2,
              'consent': true,
              'events': [
                {'status': 'assigned', 'created_at': now, 'detail': ''},
              ],
              'approved': scene.$1 == 'patient'
                  ? {
                      'text': lang == 'ar'
                          ? 'محتوى تجريبي مصادق عليه، دون نصيحة طبية.'
                          : 'Texte fictif validé, sans conseil médical.',
                      'language': lang,
                      'revision': 2,
                      'validated_at': now,
                    }
                  : null,
            };
            AuthService.instance =
                AuthService(
                    baseUrl: 'http://localhost:8000/api/v1/',
                    client: MockClient((request) async {
                      final path = request.url.path;
                      if (path.endsWith('/diseases/')) {
                        return json({
                          'results': [
                            {'id': 1, 'code': 'diabetes', 'name_fr': 'Diabète'},
                          ],
                          'next': null,
                        });
                      }
                      if (path.endsWith('/auth/specialists/')) {
                        return json({
                          'results': [
                            {
                              'id': 22,
                              'first_name': 'Médecin',
                              'last_name': 'FICTIF',
                              'specialty': 'Démonstration',
                              'available': true,
                            },
                          ],
                          'next': null,
                        });
                      }
                      if (path.endsWith('/context/')) {
                        return json({
                          'draft': {
                            'text': lang == 'ar'
                                ? 'مسودة اصطناعية غير منشورة'
                                : 'Brouillon fictif non publié',
                            'language': lang,
                            'revision': 2,
                          },
                          'dossier_measurements': store.list('measures'),
                          'dossier_documents': [
                            {'index': 0, 'text': 'Document fictif.pdf'},
                          ],
                          'measurements': [],
                          'documents': [],
                          'ai_available': false,
                          'ai_assistance_consent': false,
                        });
                      }
                      if (path.endsWith('/notifications/')) {
                        return json({
                          'results': [
                            {
                              'id': 1,
                              'question_id': 'fictive-request',
                              'status': 'answered',
                              'created_at': now,
                              'detail': '',
                            },
                          ],
                          'next': null,
                        });
                      }
                      if (path.endsWith('/faq/')) {
                        return json({
                          'results': [
                            {
                              'id': 1,
                              'question': lang == 'ar'
                                  ? 'سؤال عام تجريبي'
                                  : 'Question générale fictive',
                              'answer': 'Contenu fictif',
                              'language': lang,
                              'published_at': now,
                            },
                          ],
                          'next': null,
                        });
                      }
                      if (path.endsWith('/faq-proposals/')) {
                        return json({
                          'results': [
                            {
                              'id': 1,
                              'question': 'Question générale fictive',
                              'answer': 'Contenu fictif à relire',
                              'language': lang,
                              'revision': 1,
                              'disease': 1,
                              'synonyms': ['suivi', 'متابعة'],
                            },
                          ],
                          'next': null,
                        });
                      }
                      if (path.endsWith('/fictive-request/')) return json(q);
                      return json({
                        'results': [q],
                        'next': null,
                      });
                    }),
                  )
                  ..user = {
                    'id': 22,
                    'role': scene.$1 == 'doctor' ? 'specialist' : scene.$1,
                  };
            final key = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: key,
                child: MediSuiviApp(
                  key: ValueKey('${size.$1}-$lang-${scene.$2}'),
                  initialRoute: scene.$3 ? '/role' : scene.$2,
                ),
              ),
            );
            await tester.pumpAndSettle();
            if (scene.$3) {
              tester
                  .state<NavigatorState>(find.byType(Navigator))
                  .pushNamed(scene.$2, arguments: 'fictive-request');
              await tester.pumpAndSettle();
            }
            expect(
              tester.takeException(),
              isNull,
              reason: '${size.$1} $lang ${scene.$2}',
            );
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final png = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                'build/connected-review/${size.$1}_${lang}_${scene.$2.replaceAll('/', '_')}.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(png!.buffer.asUint8List());
              image.dispose();
            });
            await tester.pumpWidget(const SizedBox());
            await tester.pumpAndSettle();
          }
        }
      }
      AuthService.instance.user = null;
      store.role = null;
    },
  );
}
