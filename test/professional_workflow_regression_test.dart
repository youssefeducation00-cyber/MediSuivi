import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medsuiviv1/core/app_store.dart';
import 'package:medsuiviv1/core/medical_workflow.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = AppStore.instance;
  final flow = MedicalWorkflow(store);
  late String id;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await store.load();
    store.data = {'requests': []};
    store.role = 'patient';
    id = await flow.submit('Question de test', 'Hypertension', [], true);
    store.role = 'moderator';
  });

  test(
    'Une demande rejetée ne peut plus être affectée ou catégorisée',
    () async {
      await flow.moderate(id, 'rejetée', 'Hors périmètre');
      await expectLater(
        flow.moderate(id, 'affectée', 'doctor-demo'),
        throwsStateError,
      );
      await expectLater(flow.categorize(id, 'Diabète'), throwsStateError);
      expect(flow.getRequest(id)['status'], 'rejetée');
    },
  );

  test(
    'Le retrait du consentement bloque toutes les actions de modération',
    () async {
      store.role = 'patient';
      await flow.revoke(id);
      store.role = 'moderator';
      await expectLater(
        flow.moderate(id, 'affectée', 'doctor-demo'),
        throwsStateError,
      );
      await expectLater(flow.categorize(id, 'Diabète'), throwsStateError);
      expect(flow.moderatorView().single['consent'], false);
    },
  );

  test(
    'La recatégorisation retire l’accès du médecin et invalide son brouillon',
    () async {
      await flow.moderate(id, 'affectée', 'doctor-demo');
      store.role = 'doctor';
      store.doctorId = 'doctor-demo';
      await flow.draft(id, 'Ancien brouillon', 'fr');
      final revision = flow.getRequest(id)['revision'] as int;
      store.role = 'moderator';
      await flow.categorize(id, 'Asthme');
      expect(flow.getRequest(id)['status'], 'soumise');
      expect(flow.getRequest(id)['draft'], '');
      expect(flow.getRequest(id)['revision'], greaterThan(revision));
      store.role = 'doctor';
      expect(() => flow.authorized(id), throwsStateError);
    },
  );

  test(
    'Une demande clôturée reste consultable mais ne peut plus être rédigée',
    () async {
      await flow.moderate(id, 'affectée', 'doctor-demo');
      store.role = 'doctor';
      store.doctorId = 'doctor-demo';
      await flow.draft(id, 'Réponse de test', 'fr');
      await flow.validate(
        id,
        flow.getRequest(id)['revision'] as int,
        'Réponse de test',
      );
      await expectLater(
        flow.validate(
          id,
          flow.getRequest(id)['revision'] as int,
          'Réponse de test',
        ),
        throwsStateError,
      );
      store.role = 'patient';
      await flow.close(id);
      store.role = 'doctor';
      expect(flow.authorized(id)['status'], 'clôturée');
      await expectLater(flow.draft(id, 'Modification', 'fr'), throwsStateError);
    },
  );
}
