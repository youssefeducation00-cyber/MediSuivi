import 'dart:math';

import 'auth_service.dart';
import 'app_store.dart';
import 'patient_dossier.dart';

/// Real workflow operations; never read approval or assignment from the local
/// dossier backup. Only Django's role-filtered projections are authoritative.
class MedicalApi {
  MedicalApi({AuthService? auth}) : auth = auth ?? AuthService.instance;
  final AuthService auth;
  static bool get connected =>
      !AuthService.demoMode && AuthService.instance.user != null;
  static const statusLabels = {
    'submitted': 'soumise',
    'clarification': 'à préciser',
    'rejected': 'rejetée',
    'assigned': 'affectée',
    'review': 'en validation',
    'answered': 'répondue',
    'closed': 'clôturée',
  };
  static String requestId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<Map<String, dynamic>> submit({
    required String id,
    required String text,
    required String disease,
    required String language,
    required bool consent,
    required List<int> measurements,
    required List<int> documents,
    bool aiConsent = false,
    bool sharePatientContext = false,
    bool specialtySharingConsent = false,
  }) {
    final revision = AppStore.instance.data['dossierRevision'];
    if (revision is! int) {
      throw const AuthFailure(
        'Reconnectez-vous pour charger votre dossier.',
        'أعد تسجيل الدخول لتحميل ملفك.',
      );
    }
    return auth.api(
      'questions/submit-from-dossier',
      body: {
        'client_request_id': id,
        'dossier_revision': revision,
        'text': text.trim(),
        'disease': PatientDossier.diseaseCodes[disease],
        'language': language,
        'consent': consent,
        'measurement_indices': measurements,
        'document_indices': documents,
        'ai_assistance_consent': aiConsent,
        'share_patient_context': sharePatientContext,
        'specialty_sharing_consent': specialtySharingConsent,
      },
    );
  }

  Future<List<Map<String, dynamic>>> questions({
    bool unconsultedOnly = false,
  }) => auth.apiList(
    'questions',
    query: unconsultedOnly ? {'queue': 'unread'} : null,
  );
  Future<Map<String, dynamic>> question(String id) => auth.api('questions/$id');
  Future<Map<String, dynamic>> context(String id) =>
      auth.api('questions/$id/context');
  Future<Map<String, dynamic>> transition(
    String id,
    String action,
    Map<String, dynamic> data,
  ) => auth.api('questions/$id/$action', body: data);
  Future<List<Map<String, dynamic>>> catalog() => auth.apiList('diseases');
  Future<List<Map<String, dynamic>>> specialists() =>
      auth.apiList('auth/specialists');
  Future<List<Map<String, dynamic>>> proposals() =>
      auth.apiList('faq-proposals');
  Future<Map<String, dynamic>> prepareFaq(
    String id,
    Map<String, dynamic> data,
  ) async {
    final source = await auth.api('questions/$id/faq-source');
    return auth.api(
      'faq-proposals',
      body: {...data, 'source': source['source']},
    );
  }
}
