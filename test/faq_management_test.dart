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
import 'package:medsuiviv1/core/medical_workflow.dart';
import 'package:medsuiviv1/core/widgets/ms_bottom_nav.dart';
import 'package:medsuiviv1/features/shared/faq_edit_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  late AuthService previousAuth;
  setUp(() async {
    previousAuth = AuthService.instance;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.data = {'language': 'fr', 'faq': [], 'faqPrepared': []};
    AuthService.instance = AuthService();
  });
  tearDown(() => AuthService.instance = previousAuth);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Le patient accède à la FAQ depuis la navigation sans pouvoir la modifier',
    (tester) async {
      store.role = 'patient';
      await store.add('faq', {
        'question': 'Question générale visible',
        'answer': 'Réponse générale',
        'disease': 'Asthme',
        'language': 'fr',
        'validated': true,
        'at': '2026-11-16',
      });
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient/home'),
      );
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: find.byType(MsBottomNav),
          matching: find.text('FAQ'),
        ),
      );
      expect(find.text('FAQ médicale'), findsOneWidget);
      expect(find.text('Question générale visible'), findsOneWidget);
      expect(
        tester.widget<MsBottomNav>(find.byType(MsBottomNav)).selectedIndex,
        4,
      );
      expect(find.text('Modifier la FAQ'), findsNothing);
    },
  );

  testWidgets(
    'Le patient ouvre MedQuAD en français et peut afficher la version arabe',
    (tester) async {
      store.role = 'patient';
      final requestedLanguages = <String?>[];
      AuthService.instance = AuthService(
        client: MockClient((request) async {
          final library = request.url.path.endsWith('/reference-library/');
          final language = request.url.queryParameters['language'];
          if (library) requestedLanguages.add(language);
          final arabic = language == 'ar';
          return http.Response(
            jsonEncode({
              'count': library ? 1 : 0,
              'next': null,
              'results': [
                if (library)
                  {
                    'id': 1,
                    'question': arabic ? 'ما هو الربو؟' : 'Qu’est-ce que l’asthme ?',
                    'answer': arabic ? 'نص بالعربية' : 'Texte en français',
                    'focus': arabic ? 'الربو' : 'Asthme',
                    'source_name': 'MedQuAD',
                  },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      )..user = {'id': 1, 'role': 'patient'};
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient/faq'),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Consulter les fiches MedQuAD'));
      expect(find.text('Qu’est-ce que l’asthme ?'), findsOneWidget);
      await tap(tester, find.text('Français'));
      await tap(tester, find.text('العربية').last);
      final question = find.text('ما هو الربو؟');
      expect(question, findsOneWidget);
      expect(Directionality.of(tester.element(question)), TextDirection.rtl);
      await tap(tester, question);
      expect(find.text('نص بالعربية'), findsOneWidget);
      expect(requestedLanguages, ['fr', 'ar']);
    },
  );

  testWidgets(
    'Le modérateur connecté modifie une FAQ et retrouve la version en attente',
    (tester) async {
      store.role = 'moderator';
      var published = true;
      var fail = true;
      var entry = <String, dynamic>{
        'id': 1,
        'disease': 1,
        'question': 'Question publiée',
        'answer': 'Texte publié',
        'language': 'fr',
        'revision': 1,
        'synonyms': [],
        'published_at': '2026-11-16T12:00:00Z',
      };
      Map<String, dynamic>? sent;
      AuthService.instance = AuthService(
        client: MockClient((request) async {
          final path = request.url.path;
          Object data;
          var status = 200;
          if (path.endsWith('/revise/')) {
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            if (fail) {
              status = 503;
              data = {'detail': 'Indisponible'};
            } else {
              published = false;
              entry = {...entry, ...sent!, 'revision': 2};
              data = entry;
            }
          } else {
            data = {
              'results': path.endsWith('/diseases/')
                  ? [
                      {'id': 1, 'code': 'diabetes', 'name_fr': 'Diabète'},
                    ]
                  : path.endsWith('/faq-proposals/')
                  ? (published ? [] : [entry])
                  : path.endsWith('/faq/')
                  ? (published ? [entry] : [])
                  : [],
              'next': null,
            };
          }
          return http.Response(
            jsonEncode(data),
            status,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      )..user = {'id': 2, 'role': 'moderator'};
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/moderator/faq'),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Question publiée'));
      await tap(tester, find.text('Modifier la FAQ'));
      await tester.enterText(find.byType(TextFormField).at(1), 'Texte corrigé');
      await tap(tester, find.byType(CheckboxListTile));
      await tap(tester, find.text('Soumettre au médecin'));
      expect(find.byType(FaqEditDialog), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        'Texte corrigé',
      );
      fail = false;
      await tap(tester, find.text('Soumettre au médecin'));
      expect(sent!['revision'], 1);
      expect(sent!['answer'], 'Texte corrigé');
      expect(find.byType(FaqEditDialog), findsNothing);
      expect(find.text('En attente de validation du médecin'), findsOneWidget);
      expect(find.text('Aucun contenu validé trouvé'), findsNothing);
    },
  );

  testWidgets(
    'Modification démo : masquée au patient puis republiée par le médecin',
    (tester) async {
      store.role = 'moderator';
      await store.add('faq', {
        'question': 'FAQ démo',
        'answer': 'Ancien texte',
        'disease': 'Diabète',
        'language': 'fr',
        'validated': true,
        'at': '2026-11-16',
      });
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/moderator/faq'),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('FAQ démo'));
      await tap(tester, find.text('Modifier la FAQ'));
      await tester.enterText(find.byType(TextFormField).at(1), 'Nouveau texte');
      await tap(tester, find.byType(CheckboxListTile));
      await tap(tester, find.text('Soumettre au médecin'));
      expect(store.list('faq').single['validated'], false);
      expect(store.list('faqPrepared').single['answer'], 'Nouveau texte');
      store.role = 'doctor';
      await MedicalWorkflow(store)
          .publishFaq('FAQ démo', 'Nouveau texte', 'Diabète', 'fr', true);
      expect(store.list('faqPrepared'), isEmpty);
      expect(store.list('faq').single['answer'], 'Nouveau texte');
      expect(store.list('faq').single['validated'], true);
    },
  );
}
