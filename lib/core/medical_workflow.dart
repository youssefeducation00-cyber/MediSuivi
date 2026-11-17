import 'dart:math';

import 'app_store.dart';

/// Local demonstration of the specification. Server authorization must repeat
/// these rules when replacing local persistence with a remote service.
class MedicalWorkflow {
  MedicalWorkflow(this.store);
  final AppStore store;
  List<Map<String, dynamic>> get requests => store.list('requests');
  Map<String, dynamic> getRequest(String id) =>
      requests.firstWhere((r) => r['id'] == id);
  void requireRole(String role) {
    if (store.role != role) throw StateError('Accès refusé');
  }

  Map<String, dynamic> event(
    String status,
    String detail, {
    bool userContent = false,
  }) => {
    'status': status,
    'detail': detail,
    'at': DateTime.now().toIso8601String(),
    'actor': store.role,
    'userContent': userContent,
  };
  Future<String> submit(
    String text,
    String disease,
    List<Map<String, dynamic>> measures,
    bool consent,
  ) async {
    requireRole('patient');
    if (text.trim().isEmpty || text.trim().length > 4000 || !consent) {
      throw StateError('Question et consentement requis');
    }
    final random = Random.secure();
    final id =
        'Q-${List.generate(4, (_) => random.nextInt(1 << 32).toString().padLeft(10, '0')).join()}';
    await store.add('requests', {
      'id': id,
      'patient': 'patient-demo',
      'text': text.trim(),
      'disease': disease,
      'consent': consent,
      'measures': measures,
      'status': 'soumise',
      'revision': 0,
      'draft': '',
      'draftLanguage': 'fr',
      'events': [
        event('soumise', 'Demande enregistrée dans la démonstration locale'),
      ],
    });
    return id;
  }

  Future<void> update(Map<String, dynamic> request) => store.set('requests', [
    for (final r in requests)
      if (r['id'] == request['id']) request else r,
  ]);
  Future<void> moderate(String id, String action, String detail) async {
    requireRole('moderator');
    if (!['à préciser', 'rejetée', 'affectée'].contains(action) ||
        detail.trim().isEmpty) {
      throw StateError('Action et motif requis');
    }
    final r = {...getRequest(id)};
    if (r['consent'] != true ||
        ['rejetée', 'répondue', 'clôturée'].contains(r['status'])) {
      throw StateError('Demande déjà traitée');
    }
    r['status'] = action;
    r['draft'] = '';
    r.remove('approved');
    r['revision'] = (r['revision'] as int) + 1;
    if (action == 'affectée') {
      if (!['doctor-demo', 'doctor-demo-2'].contains(detail)) {
        throw StateError('Spécialiste démo non reconnu');
      }
      r['doctor'] = detail;
    } else {
      r.remove('doctor');
    }
    r['events'] = [
      ...r['events'] as List,
      event(action, detail.trim(), userContent: action != 'affectée'),
    ];
    await update(r);
  }

  Map<String, dynamic> authorized(String id) {
    requireRole('doctor');
    final r = getRequest(id);
    if (r['doctor'] != store.doctorId ||
        r['consent'] != true ||
        ![
          'affectée',
          'en validation',
          'répondue',
          'clôturée',
        ].contains(r['status'])) {
      throw StateError('Dossier non attribué ou consentement absent');
    }
    return r;
  }

  Future<void> draft(String id, String text, String language) async {
    final r = {...authorized(id)};
    if (r['status'] == 'clôturée' ||
        text.trim().isEmpty ||
        text.trim().length > 12000 ||
        !['fr', 'ar'].contains(language)) {
      throw StateError('Texte et langue requis');
    }
    r['draft'] = text.trim();
    r['draftLanguage'] = language;
    r['revision'] = (r['revision'] as int) + 1;
    r.remove('approved');
    r['status'] = 'en validation';
    r['events'] = [
      ...r['events'] as List,
      event(
        'en validation',
        'Nouvelle version ${r['revision']} ($language), validation précédente annulée',
      ),
    ];
    await update(r);
  }

  Future<void> validate(String id, int revision, String exactText) async {
    final r = {...authorized(id)};
    if (r['status'] != 'en validation' ||
        r['revision'] != revision ||
        r['draft'] != exactText ||
        exactText.trim().isEmpty) {
      throw StateError('La version a changé : relisez-la avant validation');
    }
    r['approved'] = {
      'text': exactText,
      'revision': revision,
      'language': r['draftLanguage'],
      'doctor': store.doctorId,
      'at': DateTime.now().toIso8601String(),
    };
    r['status'] = 'répondue';
    r['events'] = [
      ...r['events'] as List,
      event(
        'répondue',
        'Version exacte validée par le médecin de démonstration',
      ),
    ];
    await update(r);
  }

  List<Map<String, dynamic>> patientView() {
    requireRole('patient');
    return [
      for (final r in requests)
        if (r['patient'] == 'patient-demo')
          {
            'id': r['id'],
            'text': r['text'],
            'disease': r['disease'],
            'status': r['status'],
            'consent': r['consent'],
            'events': r['events'],
            if (r['consent'] == true &&
                r['approved'] is Map &&
                (r['approved'] as Map)['revision'] == r['revision'])
              'approved': r['approved'],
          },
    ];
  }

  List<Map<String, dynamic>> moderatorView() {
    requireRole('moderator');
    return [
      for (final r in requests)
        {
          'id': r['id'],
          'text': r['text'],
          'disease': r['disease'],
          'status': r['status'],
          'consent': r['consent'],
          'events': r['events'],
        },
    ];
  }

  Future<void> prepareFaq(
    String question,
    String answer,
    String disease,
    String language,
    bool anonymized,
  ) async {
    requireRole('moderator');
    if (!anonymized || question.trim().isEmpty || answer.trim().isEmpty) {
      throw StateError('Préparation anonymisée requise');
    }
    if (RegExp(r'\S+@\S+|\+?\d[\d\s.-]{7,}\d|Q-\d+')
        .hasMatch('$question $answer')) {
      throw StateError('Supprimez les identifiants');
    }
    await store.add('faqPrepared', {
      'question': question.trim(),
      'answer': answer.trim(),
      'disease': disease,
      'language': language,
      'at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> clarify(String id, String text) async {
    requireRole('patient');
    final r = {...getRequest(id)};
    if (r['patient'] != 'patient-demo' ||
        r['status'] != 'à préciser' ||
        r['consent'] != true ||
        text.trim().isEmpty) {
      throw StateError('Précision non autorisée');
    }
    final combined = '${r['text']}\nPrécision : ${text.trim()}';
    if (combined.length > 4000) {
      throw StateError('Question limitée à 4000 caractères');
    }
    r['text'] = combined;
    r['status'] = 'soumise';
    r['events'] = [
      ...r['events'] as List,
      event('soumise', 'Précision fournie par le patient'),
    ];
    await update(r);
  }

  Future<void> revoke(String id) async {
    requireRole('patient');
    final r = {...getRequest(id)};
    if (r['patient'] != 'patient-demo') throw StateError('Accès refusé');
    r['consent'] = false;
    r.remove('approved');
    r['events'] = [
      ...r['events'] as List,
      event(r['status'] as String, 'Consentement révoqué'),
    ];
    await update(r);
  }

  Future<void> close(String id) async {
    requireRole('patient');
    final r = {...getRequest(id)};
    if (r['patient'] != 'patient-demo' || r['status'] != 'répondue') {
      throw StateError('Seule une demande répondue peut être clôturée');
    }
    r['status'] = 'clôturée';
    r['events'] = [
      ...r['events'] as List,
      event('clôturée', 'Clôturée par le patient'),
    ];
    await update(r);
  }

  Future<void> categorize(String id, String disease) async {
    requireRole('moderator');
    final r = {...getRequest(id)};
    if (!['Diabète', 'Hypertension', 'Asthme'].contains(disease) ||
        r['consent'] != true ||
        ['rejetée', 'répondue', 'clôturée'].contains(r['status'])) {
      throw StateError('Catégorisation impossible');
    }
    if ((r['measures'] as List).any(
      (m) => (m['disease'] ?? r['disease']) != disease,
    )) {
      throw StateError('Catégorie incompatible avec les mesures jointes');
    }
    r['disease'] = disease;
    r['status'] = 'soumise';
    r.remove('doctor');
    r['draft'] = '';
    r.remove('approved');
    r['revision'] = (r['revision'] as int) + 1;
    r['events'] = [
      ...r['events'] as List,
      event(r['status'] as String, 'Catégorisation : $disease'),
    ];
    await update(r);
  }

  Future<void> publishFaq(
    String question,
    String answer,
    String disease,
    String language,
    bool anonymized,
  ) async {
    requireRole('doctor');
    if (!anonymized ||
        question.trim().isEmpty ||
        answer.trim().isEmpty ||
        !['fr', 'ar'].contains(language)) {
      throw StateError('Anonymisation et validation requises');
    }
    final text = '$question $answer';
    if (RegExp(r'\S+@\S+|\+?\d[\d\s.-]{7,}\d|Q-\d+').hasMatch(text)) {
      throw StateError('Identifiant détecté : anonymisez le contenu');
    }
    await store.add('faq', {
      'question': question.trim(),
      'answer': answer.trim(),
      'disease': disease,
      'language': language,
      'validated': true,
      'at': DateTime.now().toIso8601String(),
    });
    final matching = store
        .list('faqPrepared')
        .where(
          (entry) =>
              entry['question'] == question.trim() &&
              entry['answer'] == answer.trim() &&
              entry['language'] == language &&
              entry['disease'] == disease,
        )
        .toList();
    final replaced = matching
        .map((entry) => entry['replaces'])
        .whereType<String>()
        .toSet();
    if (replaced.isNotEmpty) {
      await store.editList(
        'faq',
        (rows) =>
            rows.where((entry) => !replaced.contains(entry['id'])).toList(),
      );
    }
    if (matching.isNotEmpty) {
      await store.editList(
        'faqPrepared',
        (rows) => rows
            .where(
              (entry) =>
                  !(entry['question'] == question.trim() &&
                      entry['answer'] == answer.trim() &&
                      entry['language'] == language &&
                      entry['disease'] == disease),
            )
            .toList(),
      );
    }
  }
}
