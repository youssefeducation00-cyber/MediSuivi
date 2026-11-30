import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/features/shared/reference_library_screen.dart';

void main() {
  late List<http.Request> requests;
  var fail = false;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    requests = [];
    fail = false;
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        requests.add(request);
        final query = request.url.queryParameters;
        final empty = (query['search'] ?? '').isNotEmpty;
        return http.Response(
          jsonEncode(
            fail
                ? {'detail': 'Service indisponible.'}
                : {
                    'count': empty ? 0 : 31,
                    'next': !empty && query['page'] == '1' ? 'page2' : null,
                    'results': empty
                        ? []
                        : [
                            {
                              'id': query['page'] == '2' ? 2 : 1,
                              'question': query['page'] == '2'
                                  ? 'Page two question'
                                  : 'What is Asthma?',
                              'answer': 'Original archival text.',
                              'focus': 'Asthma',
                              'source_name': 'NHLBI',
                              'source_url':
                                  'https://www.nhlbi.nih.gov/health/asthma',
                              'attribution': 'MedQuAD CC BY 4.0',
                              'dataset_url':
                                  'https://github.com/abachaa/MedQuAD',
                              'dataset_revision': 'pinned-revision',
                              'source_file': '8_NHLBI_QA_XML/1.xml',
                            },
                          ],
                  },
          ),
          fail ? 503 : 200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    await AuthService.instance.clear();
    AuthService.instance.user = {
      'id': 1,
      'email': 'doctor@example.test',
      'role': 'specialist',
    };
  });

  testWidgets(
    'Professional reference library shows provenance, pages, searches and clears',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ReferenceLibraryScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('en attente de révision médicale'), findsOneWidget);
      await tester.tap(find.text('What is Asthma?'));
      await tester.pumpAndSettle();
      expect(find.text('Original archival text.'), findsOneWidget);
      expect(
        find.textContaining('https://www.nhlbi.nih.gov/health/asthma'),
        findsOneWidget,
      );
      expect(find.text('Révision médicale en attente'), findsOneWidget);
      expect(find.textContaining('pinned-revision'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Suivant'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Suivant'));
      await tester.pumpAndSettle();
      expect(requests.last.url.queryParameters['page'], '2');
      expect(find.text('Page two question'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byType(TextField), 'unknown');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Aucune fiche trouvée pour ces critères.'), findsOneWidget);
      expect(requests.last.url.queryParameters['page'], '1');
      await tester.tap(find.byTooltip('Effacer la recherche'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('What is Asthma?'), findsOneWidget);
      expect(requests.every((r) => r.method == 'GET'), true);
    },
  );

  testWidgets('Failed library load offers retry without stale references', (
    tester,
  ) async {
    fail = true;
    await tester.pumpWidget(const MaterialApp(home: ReferenceLibraryScreen()));
    await tester.pumpAndSettle();
    expect(find.text('What is Asthma?'), findsNothing);
    expect(find.text('Réessayer'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('What is Asthma?'), findsOneWidget);
  });
}
