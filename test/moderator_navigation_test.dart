import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/auth_service.dart';
import 'package:medsuiviv1/core/widgets/ms_bottom_nav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Modérateur connecté : profil, demandes et ouverture du détail', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final previousAuth = AuthService.instance;
    addTearDown(() => AuthService.instance = previousAuth);
    await AppStore.instance.load();
    await AppStore.instance.set('language', 'fr');
    AppStore.instance.role = 'moderator';
    final question = <String, dynamic>{
      'id': 'request-1',
      'text': 'Question test hypertension',
      'disease': 1,
      'status': 'submitted',
      'consent': true,
      'revision': 1,
      'events': [],
    };
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        final path = request.url.path;
        final Object data = path.endsWith('/questions/request-1/')
            ? question
            : {
                'results': path.endsWith('/questions/')
                    ? [question]
                    : path.endsWith('/diseases/')
                    ? [
                        {'id': 1, 'name_fr': 'Hypertension'},
                      ]
                    : [],
                'next': null,
              };
        return http.Response(
          jsonEncode(data),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    )..user = {'email': 'moderateur@example.test', 'role': 'moderator'};
    await tester.pumpWidget(
      const MediSuiviApp(initialRoute: '/moderator/activity'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Profil modérateur'), findsOneWidget);
    expect(find.text('moderateur@example.test'), findsOneWidget);
    expect(find.text('Question test hypertension'), findsNothing);
    expect(
      tester.widget<MsBottomNav>(find.byType(MsBottomNav)).selectedIndex,
      3,
    );
    await tester.tap(find.text('Demandes'));
    await tester.pumpAndSettle();
    expect(find.text('Question test hypertension'), findsOneWidget);
    expect(
      tester.widget<MsBottomNav>(find.byType(MsBottomNav)).selectedIndex,
      1,
    );
    await tester.tap(find.text('Question test hypertension'));
    await tester.pumpAndSettle();
    expect(find.text('Détail de la demande'), findsOneWidget);
    expect(find.text('Enregistrer la catégorie'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
