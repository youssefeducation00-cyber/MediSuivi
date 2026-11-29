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
  final plan = CarePlan(store);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.role = 'patient';
  });
  test(
    'Treatment details persist through edits and invalid dates are rejected',
    () async {
      await plan.saveTreatment(
        name: 'Médicament prescrit',
        dosage: 'Selon ordonnance',
        active: true,
        details: {
          'strength': '500 mg',
          'dose': '1 comprimé',
          'frequency': 'Selon ordonnance',
          'startDate': '01/02/2026',
          'endDate': '15/02/2026',
          'prescriber': 'Service prescripteur',
        },
      );
      final id = store.list('treatments').single['id'] as String;
      await store.load();
      expect(store.list('treatments').single['details']['strength'], '500 mg');
      await plan.saveTreatment(
        id: id,
        name: 'Nom corrigé',
        dosage: 'Selon ordonnance',
        active: true,
      );
      expect(
        store.list('treatments').single['details']['prescriber'],
        'Service prescripteur',
      );
      for (final details in [
        {'startDate': '31/02/2026'},
        {'startDate': '15/02/2026', 'endDate': '01/02/2026'},
      ]) {
        await expectLater(
          plan.saveTreatment(
            id: id,
            name: 'Nom corrigé',
            dosage: 'Selon ordonnance',
            active: true,
            details: details,
          ),
          throwsArgumentError,
        );
      }
      expect(
        store.list('treatments').single['details']['endDate'],
        '15/02/2026',
      );
    },
  );

  test('Migration invalide conserve la copie originale et ne remplit pas le coffre', () async {
    const raw = '{"measures": "corrompu"}';
    SharedPreferences.setMockInitialValues({'medisuivi.local.v1': raw});
    await expectLater(store.load(), throwsStateError);
    expect(
      (await SharedPreferences.getInstance()).getString('medisuivi.local.v1'),
      raw,
    );
    expect(
      await const FlutterSecureStorage().read(key: 'medisuivi.secure.v2'),
      isNull,
    );
  });
  test('Les anciens traitements et rappels gardent leur contenu et des identifiants stables', () async {
    await store.add('treatments', {'text': 'Ordonnance existante'});
    await store.add('reminders', {'text': 'Ancien rappel'});
    await plan.initialize();
    final original = store.list('reminders').single;
    expect(original['text'], 'Ancien rappel');
    expect(original['time'], isNull);
    await store.load();
    await plan.initialize();
    expect(store.list('reminders').single['id'], original['id']);
  });
  test(
    'Traitement associé, édition persistante et suppression sans lien orphelin',
    () async {
      await plan.saveTreatment(
        name: 'Traitement prescrit',
        dosage: 'Selon ordonnance',
        active: true,
      );
      final id = store.list('treatments').single['id'] as String;
      await plan.saveReminder(
        title: 'Prise',
        time: '08:00',
        recurrence: 'daily',
        treatmentId: id,
        enabled: true,
      );
      final reminder = store.list('reminders').single['id'] as String;
      await expectLater(plan.remove('treatments', id), throwsStateError);
      await plan.saveTreatment(
        id: id,
        name: 'Libellé corrigé',
        dosage: 'Selon ordonnance',
        active: true,
      );
      await store.load();
      expect(store.list('treatments').single['name'], 'Libellé corrigé');
      await plan.saveReminder(
        id: reminder,
        title: 'Prise',
        time: '08:00',
        recurrence: 'daily',
        enabled: true,
      );
      await plan.remove('treatments', id);
      expect(store.list('treatments'), isEmpty);
      expect(store.list('reminders').single['treatmentId'], isNull);
    },
  );
  test('Double prise refusée, historique préservé après édition et récurrence quotidienne', () async {
    await plan.saveReminder(
      title: 'Mesure',
      time: '08:00',
      recurrence: 'daily',
      enabled: true,
    );
    final id = store.list('reminders').single['id'] as String;
    final monday = DateTime(2026, 11, 2, 8);
    await plan.record(id, 'taken', at: monday);
    await plan.saveReminder(
      id: id,
      title: 'Mesure corrigée',
      time: '09:00',
      recurrence: 'daily',
      enabled: true,
    );
    await expectLater(plan.record(id, 'taken', at: monday), throwsStateError);
    await plan.record(id, 'skipped', at: monday.add(const Duration(days: 1)));
    expect((store.list('reminders').single['history'] as List).length, 2);
  });
  test(
    'Une fois désactive le rappel ; jours ouvrés refuse le week-end',
    () async {
      await plan.saveReminder(
        title: 'Unique',
        time: '08:00',
        recurrence: 'once',
        enabled: true,
      );
      await plan.record(
        store.list('reminders').single['id'] as String,
        'taken',
      );
      expect(store.list('reminders').single['enabled'], false);
      await plan.saveReminder(
        title: 'Semaine',
        time: '09:00',
        recurrence: 'weekdays',
        enabled: true,
      );
      await expectLater(
        plan.record(
          store.list('reminders').last['id'] as String,
          'taken',
          at: DateTime(2026, 11, 7),
        ),
        throwsStateError,
      );
    },
  );
  test('Validations, rôle patient et écritures simultanées', () async {
    await expectLater(
      plan.saveReminder(
        title: 'x',
        time: '25:00',
        recurrence: 'daily',
        enabled: true,
      ),
      throwsArgumentError,
    );
    await expectLater(
      plan.saveTreatment(name: 'x', dosage: '', active: true),
      throwsArgumentError,
    );
    store.role = 'doctor';
    await expectLater(
      plan.saveTreatment(name: 'x', dosage: 'x', active: true),
      throwsStateError,
    );
    store.role = 'patient';
    await Future.wait([
      for (var i = 0; i < 10; i++)
        plan.saveReminder(
          title: 'R$i',
          time: '08:00',
          recurrence: 'daily',
          enabled: true,
        ),
    ]);
    expect(store.list('reminders').length, 10);
  });
  testWidgets(
    'Créer, modifier et supprimer un traitement sur mobile, avec formulaire arabe',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MediSuiviApp());
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed('/patient/treatments');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter un traitement prescrit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Traitement test',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Selon ordonnance',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('treatment:strength')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('treatment:strength')),
        '500 mg',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(store.list('treatments').single['name'], 'Traitement test');
      expect(store.list('treatments').single['details']['strength'], '500 mg');
      await tester.tap(find.byTooltip('Modifier'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Libellé corrigé',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Supprimer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();
      expect(store.list('treatments'), isEmpty);
      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة علاج موصوف'));
      await tester.pumpAndSettle();
      expect(find.text('الجرعة الموصوفة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Le raccourci patient permet de programmer une prise liée au médicament',
    (tester) async {
      await plan.saveTreatment(
        name: 'Médicament test',
        dosage: 'Selon ordonnance',
        active: true,
      );
      await tester.pumpWidget(
        const MediSuiviApp(initialRoute: '/patient/home'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Mes médicaments'));
      await tester.tap(find.text('Mes médicaments'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Planifier une prise'));
      await tester.tap(find.text('Planifier une prise'));
      await tester.pumpAndSettle();
      final dialog = find.byType(AlertDialog);
      final fields = find.descendant(
        of: dialog,
        matching: find.byType(TextFormField),
      );
      await tester.tap(fields.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final reminder = store.list('reminders').single;
      expect(reminder['treatmentId'], store.list('treatments').single['id']);
      expect(reminder['title'], 'Médicament test');
      expect(find.text('Mes rappels'), findsOneWidget);
    },
  );
  testWidgets(
    'Création d’un rappel avec heure puis suivi visible sur l’accueil',
    (tester) async {
      await tester.pumpWidget(const MediSuiviApp());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pushNamed('/patient/reminders');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajouter un rappel'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'Mesure du jour',
      );
      await tester.tap(find.byType(TextFormField).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        store.list('reminders').single['time'],
        matches(RegExp(r'^\d{2}:\d{2}$')),
      );
      navigator.pushNamed('/patient/home');
      await tester.pumpAndSettle();
      expect(find.text('Rappels à suivre : 1'), findsOneWidget);
      navigator.pop();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Marquer effectué'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marquer effectué'));
      await tester.pumpAndSettle();
      expect((store.list('reminders').single['history'] as List).length, 1);
      expect(find.text('Enregistré aujourd’hui'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'La dernière mesure reste visible hors de la période de la courbe',
    (tester) async {
      await store.add('measures', {
        'value': 1.1,
        'unit': 'g/L',
        'date': DateTime.now()
            .subtract(const Duration(days: 45))
            .toIso8601String(),
      });
      await tester.pumpWidget(const MediSuiviApp());
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed('/patient/diabetes');
      await tester.pumpAndSettle();
      expect(find.text('1.1 g/L'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Un ancien relevé sans date valide ne casse pas le suivi', (
    tester,
  ) async {
    await store.add('measures', {'value': 1.1, 'date': 'invalide'});
    await tester.pumpWidget(const MediSuiviApp());
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed('/patient/diabetes');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Aucune mesure enregistrée.'), findsOneWidget);
  });
}
