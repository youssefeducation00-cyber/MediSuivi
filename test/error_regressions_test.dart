import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/app.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/care_plan.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.role = 'patient';
  });
  Future<void> open(WidgetTester tester, String route) async {
    await tester.pumpWidget(const MediSuiviApp());
    tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Courbe : une date compacte valide ne provoque pas de dépassement de chaîne',
    (tester) async {
      final date = DateTime.now()
          .toIso8601String()
          .substring(0, 10)
          .replaceAll('-', '');
      await store.add('measures', {'value': 1.1, 'unit': 'g/L', 'date': date});
      await open(tester, '/patient/diabetes');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Accueil : une ancienne mesure sans date ne provoque pas de plantage',
    (tester) async {
      await store.add('measures', {'value': 1.2});
      await store.add('measures', {
        'value': 1.1,
        'date': DateTime.now().toIso8601String(),
      });
      await open(tester, '/patient/home');
      expect(tester.takeException(), isNull);
      expect(find.text('1.1 g/L'), findsOneWidget);
      expect(store.list('measures').length, 2);
    },
  );
  testWidgets(
    'Suivi : une valeur structurée incomplète reste consultable sans plantage',
    (tester) async {
      await store.add('measures', {
        'date': DateTime.now().toIso8601String(),
        'values': {'Glycémie': 'ancienne valeur illisible'},
      });
      await open(tester, '/patient/diabetes');
      expect(tester.takeException(), isNull);
      expect(find.text('Mesure incomplète'), findsOneWidget);
      expect(store.list('measures').length, 1);
    },
  );
  testWidgets(
    'Rappel : le sélecteur reprend l’heure enregistrée pendant la modification',
    (tester) async {
      await CarePlan(store).saveReminder(
        title: 'Mesure',
        time: '04:17',
        recurrence: 'daily',
        enabled: true,
      );
      await open(tester, '/patient/reminders');
      await tester.ensureVisible(find.byTooltip('Modifier'));
      await tester.tap(find.byTooltip('Modifier'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextFormField).at(1));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TimePickerDialog>(find.byType(TimePickerDialog))
            .initialTime,
        const TimeOfDay(hour: 4, minute: 17),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
