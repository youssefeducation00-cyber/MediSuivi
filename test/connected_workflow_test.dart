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
import 'package:medsuiviv1/core/medical_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  late Map<String, dynamic> question;
  late Map<String, dynamic> context;
  late List<http.Request> requests;
  var denied = false;
  var failSave = false;
  var notificationRead = false;
  http.Response json(dynamic data, [int status = 200]) => http.Response(
    jsonEncode(data),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
  Map<String, dynamic> page(List<dynamic> rows) => {
    'results': rows,
    'next': null,
  };

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.data = {
      'language': 'fr',
      'dossierRevision': 4,
      'selection:/diseases:Diabète': true,
      'requests': [
        {
          'id': 'fake',
          'approved': {'text': 'FAKE LOCAL APPROVAL'},
        },
      ],
    };
    question = {
      'id': 'question-1',
      'text': 'Question enregistrée sur le serveur',
      'disease': 1,
      'status': 'assigned',
      'consent': true,
      'revision': 1,
      'approved': null,
      'events': [],
    };
    context = {
      'draft': null,
      'dossier_measurements': [],
      'dossier_documents': [],
      'measurements': [],
      'documents': [],
      'ai_available': false,
      'ai_assistance_consent': false,
    };
    requests = [];
    denied = false;
    failSave = false;
    notificationRead = false;
    AuthService.instance = AuthService(
      baseUrl: 'http://localhost:8000/api/v1/',
      client: MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path == '/api/v1/diseases/') {
          return json(
            page([
              {
                'id': 1,
                'code': 'diabetes',
                'name_fr': 'Diabète',
                'name_ar': 'السكري',
              },
            ]),
          );
        }
        if (path == '/api/v1/questions/notifications/') {
          return json(
            page([
              {
                'id': 45,
                'question_id': 'question-1',
                'status': 'assigned',
                'is_read': notificationRead,
                'created_at': '2026-11-17T10:00:00Z',
                'detail': '',
              },
            ]),
          );
        }
        if (path == '/api/v1/questions/read-notifications/') {
          expect(jsonDecode(request.body)['ids'], [45]);
          notificationRead = true;
          return json({'read': 1});
        }
        if (path == '/api/v1/questions/') return json(page([question]));
        if (path == '/api/v1/questions/question-1/') {
          return denied
              ? json({'detail': 'Demande inaccessible'}, 404)
              : json(question);
        }
        if (path.endsWith('/context/')) {
          return denied
              ? json({'detail': 'Demande inaccessible'}, 404)
              : json(context);
        }
        if (path.endsWith('/draft/')) {
          if (failSave) return json({'detail': 'Service indisponible'}, 503);
          final body = jsonDecode(request.body) as Map;
          question = {
            ...question,
            'status': 'review',
            'revision': (question['revision'] as int) + 1,
            'approved': null,
          };
          context['draft'] = {
            'text': body['text'],
            'language': body['language'],
            'revision': question['revision'],
            'validated_at': null,
          };
          return json(question);
        }
        if (path.endsWith('/translate/')) {
          return json({'text': 'Traduction proposée', 'language': 'ar'});
        }
        if (path.endsWith('/validate/')) {
          final body = jsonDecode(request.body) as Map;
          if (body['text'] != context['draft']['text'] ||
              body['revision'] != question['revision']) {
            return json({'detail': 'Version modifiée'}, 400);
          }
          question = {
            ...question,
            'status': 'answered',
            'approved': {
              ...context['draft'] as Map,
              'validated_at': '2026-11-13T12:00:00Z',
            },
          };
          return json(question);
        }
        if (path.endsWith('/submit-from-dossier/')) return json(question, 201);
        if (path == '/api/v1/faq/') {
          final ar = request.url.queryParameters['language'] == 'ar';
          return json(
            page([
              {
                'id': 9,
                'question': ar
                    ? 'سؤال عام مصادق عليه'
                    : 'Question générale validée',
                'answer': ar ? 'نص عام تجريبي' : 'Contenu de test',
                'language': ar ? 'ar' : 'fr',
                'published_at': '2026-11-13',
              },
            ]),
          );
        }
        return json(page([]));
      }),
    )..user = {'id': 12, 'role': 'patient', 'email': 'patient@example.test'};
    store.role = 'patient';
  });
  tearDown(() {
    AuthService.instance.user = null;
    store.role = null;
  });

  testWidgets(
    'Notifications can be marked read and remain read after refresh',
    (tester) async {
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient/notifications'),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 non lues'), findsOneWidget);
      await tester.ensureVisible(find.text('Tout marquer comme lu'));
      await tester.tap(find.text('Tout marquer comme lu'));
      await tester.pumpAndSettle();
      expect(notificationRead, true);
      expect(find.text('0 non lues'), findsOneWidget);
      expect(find.text('Tout marquer comme lu'), findsNothing);
    },
  );

  test('Submission contains only explicit selection references and a stable retry identifier', () async {
    final id = MedicalApi.requestId();
    expect(
      RegExp(
        r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
      ).hasMatch(id),
      isTrue,
    );
    final api = MedicalApi();
    for (var i = 0; i < 2; i++) {
      await api.submit(
        id: id,
        text: 'Question',
        disease: 'Diabète',
        language: 'fr',
        consent: true,
        measurements: [1],
        documents: [0],
      );
    }
    final bodies = requests
        .where((r) => r.method == 'POST')
        .map((r) => jsonDecode(r.body) as Map)
        .toList();
    expect(bodies, hasLength(2));
    expect(bodies[0], bodies[1]);
    expect(bodies[0]['measurement_indices'], [1]);
    expect(bodies[0]['document_indices'], [0]);
    expect(bodies[0]['dossier_revision'], 4);
    expect(bodies[0]['ai_assistance_consent'], false);
    expect(bodies[0].containsKey('requests'), false);
    expect(bodies[0].containsKey('approved'), false);
  });

  test('API consumes every page and preserves safe query encoding', () async {
    final api = AuthService(
      baseUrl: 'http://localhost:8000/api/v1/',
      client: MockClient((request) async {
        expect(request.url.queryParameters['search'], 'متابعة glycémie');
        final page = int.parse(request.url.queryParameters['page']!);
        return json({
          'results': [
            {'id': page},
          ],
          'next': page == 1 ? 'http://localhost:8000/api/v1/faq/?page=2' : null,
        });
      }),
    )..user = {'id': 12, 'role': 'patient'};
    expect(
      (await api.apiList(
        'faq',
        query: {'search': 'متابعة glycémie'},
      )).map((r) => r['id']),
      [1, 2],
    );
  });

  testWidgets(
    'Patient renders only server-authorized answers and ignores local approvals',
    (tester) async {
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient/request-status'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Question enregistrée sur le serveur'));
      await tester.pumpAndSettle();
      expect(find.text('FAKE LOCAL APPROVAL'), findsNothing);
      expect(
        find.text('Aucune réponse validée disponible dans votre langue.'),
        findsOneWidget,
      );
      expect(requests.any((r) => r.url.path.endsWith('/context/')), false);
      question['approved'] = {
        'text': 'STALE SERVER ANSWER',
        'language': 'fr',
        'revision': 0,
      };
      final refresh = find.widgetWithText(OutlinedButton, 'Actualiser');
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(find.text('STALE SERVER ANSWER'), findsNothing);
    },
  );

  testWidgets(
    'Doctor saves a draft, validates exact server version, and loses context after permission denial',
    (tester) async {
      store.role = 'doctor';
      AuthService.instance.user = {'id': 22, 'role': 'specialist'};
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/doctor/requests'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Question enregistrée sur le serveur'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(
        find.byType(TextField).first,
        'Réponse fictive relue',
      );
      final save = find.widgetWithText(
        OutlinedButton,
        'Enregistrer une nouvelle version',
      );
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(question['approved'], isNull);
      final validate = find.widgetWithText(
        OutlinedButton,
        'Valider le texte exact et transmettre au patient',
      );
      await tester.ensureVisible(validate);
      await tester.tap(validate);
      await tester.pumpAndSettle();
      expect(question['approved']['text'], 'Réponse fictive relue');
      denied = true;
      final refresh = find.widgetWithText(OutlinedButton, 'Actualiser');
      await tester.ensureVisible(refresh);
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(find.text('Réponse fictive relue'), findsNothing);
      expect(find.text('Demande inaccessible'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Server save error remains visible and never reports a successful validation',
    (tester) async {
      store.role = 'doctor';
      AuthService.instance.user = {'id': 22, 'role': 'specialist'};
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/doctor/requests'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Question enregistrée sur le serveur'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, 'Réponse');
      failSave = true;
      final save = find.widgetWithText(
        OutlinedButton,
        'Enregistrer une nouvelle version',
      );
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(question['approved'], isNull);
      expect(
        find.text('Service indisponible. Réessayez plus tard.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Réponse',
      );
      failSave = false;
      notificationRead = false;
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(context['draft']['text'], 'Réponse');
    },
  );

  testWidgets(
    'La traduction IA conserve le texte en cours et affiche sa proposition',
    (tester) async {
      store.role = 'doctor';
      AuthService.instance.user = {'id': 22, 'role': 'specialist'};
      context['ai_available'] = true;
      context['ai_assistance_consent'] = true;
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/doctor/requests'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('Question enregistrée sur le serveur'),
      );
      await tester.tap(find.text('Question enregistrée sur le serveur'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(
        find.byType(TextField).first,
        'Texte non enregistré',
      );
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      final translate = find.widgetWithText(
        OutlinedButton,
        'Proposer une traduction dans la langue sélectionnée (IA)',
      );
      await tester.ensureVisible(translate);
      await tester.tap(translate);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Texte non enregistré',
      );
      expect(find.text('Traduction proposée'), findsOneWidget);
      expect(question['status'], 'assigned');
    },
  );

  testWidgets(
    'FAQ searches the server in the selected language, without local unpublished content',
    (tester) async {
      store.data['faq'] = [
        {'question': 'LOCAL PRIVATE', 'answer': 'draft'},
      ];
      await tester.pumpWidget(const MediSuiviApp(initialRoute: '/patient/faq'));
      await tester.pumpAndSettle();
      expect(find.text('Question générale validée'), findsOneWidget);
      expect(find.text('LOCAL PRIVATE'), findsNothing);
      await tester.enterText(find.byType(TextField), 'contrôle');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        requests
            .lastWhere((r) => r.url.path.endsWith('/faq/'))
            .url
            .queryParameters['search'],
        'contrôle',
      );
      final dropdown = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('العربية').last);
      await tester.pumpAndSettle();
      expect(find.text('سؤال عام مصادق عليه'), findsOneWidget);
      expect(find.text('Question générale validée'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
