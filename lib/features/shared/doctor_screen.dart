import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/auth_service.dart';
import '../../core/medical_workflow.dart';
import '../../core/measurement_format.dart';
import '../../core/search_text.dart';
import '../../core/widgets/ms_page.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_request_card.dart';
import '../specs/screen_spec.dart';

class DoctorScreen extends StatefulWidget {
  const DoctorScreen({super.key, required this.route, this.questionId});
  final String route;
  final String? questionId;

  @override
  State<DoctorScreen> createState() => _DoctorScreenState();
}

class _DoctorScreenState extends State<DoctorScreen> {
  final store = AppStore.instance;
  late final flow = MedicalWorkflow(store);
  final reply = TextEditingController();
  final faqQuestion = TextEditingController();
  final faqAnswer = TextEditingController();
  String language = 'fr';
  String disease = 'Diabète';
  String filter = 'all', query = '';

  bool matchesRequest(Map<String, dynamic> r, bool dashboard) =>
      (!dashboard || filter == 'all' || r['status'] == filter) &&
      matchesSearch(
        '${r['id']} ${r['text']} ${diseaseLabel(r['disease'] as String)}',
        query,
      );

  void refresh() {
    if (mounted) setState(() {});
  }

  bool anonymized = false;
  bool busy = false;
  String? error;

  List<Map<String, dynamic>> get requests => flow.requests
      .where(
        (r) =>
            r['doctor'] == store.doctorId &&
            r['consent'] == true &&
            [
              'affectée',
              'en validation',
              'répondue',
              'clôturée',
            ].contains(r['status']),
      )
      .toList()
      .reversed
      .toList();

  Map<String, dynamic>? get current {
    for (final r in requests) {
      if (r['id'] == widget.questionId) return r;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    store.addListener(refresh);
    language = isArabic ? 'ar' : 'fr';
    final r = current;
    if (r != null) {
      reply.text = r['draft'] as String? ?? '';
      language = r['draftLanguage'] as String? ?? language;
    }
  }

  @override
  void dispose() {
    store.removeListener(refresh);
    reply.dispose();
    faqQuestion.dispose();
    faqAnswer.dispose();
    super.dispose();
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = uiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void open(String route, [String? id]) =>
      Navigator.of(context).pushNamed(route, arguments: id);

  Widget action(String label, IconData icon, VoidCallback onPressed) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: ['/doctor/request', '/doctor/context'].contains(widget.route)
        ? OutlinedButton.icon(
            onPressed: busy ? null : onPressed,
            icon: Icon(icon, size: 20),
            label: Text(label),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              backgroundColor: Colors.white,
              alignment: AlignmentDirectional.centerStart,
              side: const BorderSide(color: Color(0xFFE6ECF3)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          )
        : FilledButton.icon(
            onPressed: busy ? null : onPressed,
            icon: Icon(icon, size: 20),
            label: Text(label),
          ),
  );

  Widget note(String fr, String ar, [IconData icon = Icons.info_outline]) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: MsInfoCard(subtitle: tr(fr, ar)),
      );

  String requestStatus(String status) => switch (status) {
    'affectée' => tx('À examiner'),
    'en validation' => tx('À valider'),
    'clôturée' => tx('clôturée'),
    _ => tx('Répondue'),
  };

  Widget languages() => DropdownButtonFormField<String>(
    isExpanded: true,
    itemHeight: null,
    initialValue: language,
    decoration: InputDecoration(
      labelText: tr('Langue de la réponse', 'لغة الإجابة'),
    ),
    items: const [
      DropdownMenuItem(value: 'fr', child: Text('Français')),
      DropdownMenuItem(value: 'ar', child: Text('العربية')),
    ],
    onChanged: busy ? null : (v) => setState(() => language = v!),
  );

  List<Widget> requestList({bool dashboard = false}) => [
    TextField(
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        labelText: tr('Rechercher une demande', 'البحث عن طلب'),
      ),
      onChanged: (value) => setState(() => query = value),
    ),
    const SizedBox(height: 12),
    if (dashboard) ...[
      MsInfoCard(
        title: tr('Espace professionnel de démonstration', 'فضاء مهني تجريبي'),
        subtitle: tx('Accès uniquement aux demandes attribuées.'),
      ),
      const SizedBox(height: 12),
      MsStatRow(
        items: [
          for (final entry in [
            ('affectée', 'À examiner'),
            ('en validation', 'À valider'),
            ('répondue', 'Répondues'),
          ])
            SpecItem(
              title: entry.$2,
              value: '${requests.where((r) => r['status'] == entry.$1).length}',
            ),
        ],
      ),
      const SizedBox(height: 12),
      ExpansionTile(
        title: Text(tx('Filtres')),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final entry in [
                ('all', tr('Toutes', 'الكل')),
                ('affectée', tx('affectée')),
                ('en validation', tx('en validation')),
                ('répondue', tx('répondue')),
                ('clôturée', tx('clôturée')),
              ])
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: filter == entry.$1,
                  onSelected: (_) => setState(() => filter = entry.$1),
                ),
            ],
          ),
        ],
      ),
    ],
    if (requests.where((r) => matchesRequest(r, dashboard)).isEmpty)
      note(
        requests.isEmpty
            ? 'Aucune demande attribuée avec consentement actif. Le patient doit soumettre une question, puis le modérateur vous l’affecter.'
            : 'Aucune demande ne correspond aux filtres.',
        requests.isEmpty
            ? 'لا توجد طلبات معيّنة بموافقة سارية. يرسل المريض سؤالاً ثم يعيّنه المشرف لك.'
            : 'لا توجد طلبات تطابق المرشحات.',
        Icons.inbox_outlined,
      ),
    for (final r in requests.where((r) => matchesRequest(r, dashboard)))
      MsRequestCard(
        id: r['id'] as String,
        question: r['text'] as String,
        disease: r['disease'] as String,
        status: requestStatus(r['status'] as String),
        onTap: () => open(
          dashboard ? '/doctor/request' : widget.route,
          r['id'] as String,
        ),
      ),
  ];

  List<Widget> details(Map<String, dynamic> r) => [
    Text(
      diseaseLabel(r['disease'] as String),
      style: Theme.of(context).textTheme.titleLarge,
    ),
    Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(r['text'] as String),
      ),
    ),
    note(
      'Consentement actif : seuls les éléments sélectionnés pour cette demande sont accessibles.',
      'موافقة سارية: يمكن الاطلاع على المعلومات المحددة لهذا الطلب فقط.',
      Icons.privacy_tip_outlined,
    ),
    action(
      tr('Voir le contexte autorisé', 'عرض المعلومات المسموح بها'),
      Icons.folder_outlined,
      () => open('/doctor/context', r['id'] as String),
    ),
    if (r['status'] != 'clôturée')
      action(
        tr('Rédiger une réponse', 'كتابة إجابة'),
        Icons.edit_note,
        () => open('/doctor/reply', r['id'] as String),
      ),
    if (r['status'] != 'clôturée' && (r['draft'] as String? ?? '').isNotEmpty)
      action(
        tr('Relire la version enregistrée', 'مراجعة النسخة المحفوظة'),
        Icons.verified_outlined,
        () => open('/doctor/validation', r['id'] as String),
      ),
    if (r['status'] != 'clôturée')
      action(
        tr('Assistance IA', 'مساعدة الذكاء الاصطناعي'),
        Icons.auto_awesome_outlined,
        () => open('/doctor/ai-draft', r['id'] as String),
      ),
    if (r['approved'] is Map && ['répondue', 'clôturée'].contains(r['status']))
      MsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Réponse validée', 'إجابة مصادق عليها')),
            SelectableText((r['approved'] as Map)['text'] as String),
          ],
        ),
      ),
    Text(
      tr('Historique de la demande', 'سجل الطلب'),
      style: Theme.of(context).textTheme.titleMedium,
    ),
    for (final event in r['events'] as List)
      ListTile(
        title: Text(tx(event['status'] as String)),
        subtitle: Text(event['at'] as String),
      ),
  ];

  List<Widget> contextView(Map<String, dynamic> r) => [
    Text(r['text'] as String),
    note(
      'Le dossier complet reste masqué. Seules les mesures jointes par le patient sont affichées.',
      'يبقى الملف الكامل مخفياً. تظهر فقط القياسات التي أرفقها المريض.',
      Icons.lock_outline,
    ),
    if ((r['measures'] as List).isEmpty)
      Text(tr('Aucune mesure jointe.', 'لا توجد قياسات مرفقة.')),
    for (final m in r['measures'] as List)
      Card(
        child: ListTile(
          title: Text(measurementLabel(Map<String, dynamic>.from(m as Map))),
          subtitle: Text(
            '${m['date']}\n${tx(m['context'] as String?)}\n${m['symptoms'] ?? m['note'] ?? ''}',
          ),
        ),
      ),
    if (r['status'] != 'clôturée')
      action(
        tr('Rédiger une réponse', 'كتابة إجابة'),
        Icons.edit_note,
        () => open('/doctor/reply', r['id'] as String),
      ),
  ];

  List<Widget> editor(Map<String, dynamic> r) => [
    Text(r['text'] as String),
    MsInfoCard(
      title: tx('Mode réponse directe'),
      subtitle: tx(
        'Le service reste disponible même si l’IA est indisponible.',
      ),
    ),
    const SizedBox(height: 12),
    languages(),
    const SizedBox(height: 16),
    TextField(
      controller: reply,
      minLines: 5,
      maxLines: 12,
      maxLength: 12000,
      enabled: !busy,
      decoration: InputDecoration(
        labelText: tr('Réponse médicale', 'الإجابة الطبية'),
        border: const OutlineInputBorder(),
      ),
    ),
    action(
      tr('Enregistrer et préparer la validation', 'حفظ وتحضير المصادقة'),
      Icons.save_outlined,
      () => perform(() async {
        await flow.draft(r['id'] as String, reply.text, language);
        if (mounted) open('/doctor/validation', r['id'] as String);
      }),
    ),
  ];

  List<Widget> validation(Map<String, dynamic> r) => [
    note(
      'Vous validez ce texte exact. Toute correction ou traduction exige une nouvelle validation.',
      'تصادق على هذا النص بالضبط. كل تصحيح أو ترجمة يتطلب مصادقة جديدة.',
      Icons.verified_outlined,
    ),
    if ((r['draft'] as String? ?? '').isEmpty)
      Text(tr('Aucune version à valider.', 'لا توجد نسخة للمصادقة.'))
    else ...[
      Text(
        '${tr('Version', 'النسخة')} ${r['revision']} · ${r['draftLanguage']}',
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SelectableText(r['draft'] as String),
        ),
      ),
      if (r['status'] == 'répondue')
        note(
          'Cette version a déjà été validée.',
          'تمت المصادقة على هذه النسخة.',
        )
      else
        action(
          tr(
            'Valider et rendre visible au patient',
            'المصادقة وعرض الإجابة للمريض',
          ),
          Icons.check_circle_outline,
          () => perform(() async {
            await flow.validate(
              r['id'] as String,
              r['revision'] as int,
              r['draft'] as String,
            );
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    tr(
                      'Réponse validée dans la démonstration locale.',
                      'تمت المصادقة على الإجابة في العرض المحلي.',
                    ),
                  ),
                ),
              );
            }
          }),
        ),
    ],
    action(
      tr('Corriger ou traduire', 'تصحيح أو ترجمة'),
      Icons.edit_outlined,
      () => open('/doctor/reply', r['id'] as String),
    ),
  ];

  List<Widget> faq() => [
    note(
      'Publication séparée : relisez le contenu général et vérifiez l’anonymisation.',
      'نشر منفصل: راجع المحتوى العام وتحقق من إزالة البيانات الشخصية.',
      Icons.privacy_tip_outlined,
    ),
    for (final proposal in store.list('faqPrepared'))
      Card(
        child: ListTile(
          title: Text(proposal['question'] as String),
          subtitle: Text(tr('Proposition non publiée', 'اقتراح غير منشور')),
          onTap: busy
              ? null
              : () => setState(() {
                  faqQuestion.text = proposal['question'] as String;
                  faqAnswer.text = proposal['answer'] as String;
                  disease = proposal['disease'] as String;
                  language = proposal['language'] as String;
                  anonymized = false;
                }),
        ),
      ),
    TextField(
      controller: faqQuestion,
      enabled: !busy,
      maxLength: 4000,
      decoration: InputDecoration(
        labelText: tr('Question générale', 'سؤال عام'),
      ),
    ),
    TextField(
      controller: faqAnswer,
      enabled: !busy,
      minLines: 4,
      maxLines: 10,
      maxLength: 12000,
      decoration: InputDecoration(
        labelText: tr('Réponse générale', 'إجابة عامة'),
      ),
    ),
    DropdownButton<String>(
      value: disease,
      items: [
        for (final d in ['Diabète', 'Hypertension', 'Asthme'])
          DropdownMenuItem(value: d, child: Text(diseaseLabel(d))),
      ],
      onChanged: busy ? null : (v) => setState(() => disease = v!),
    ),
    // Key refreshes the initial selection when a prepared proposal is opened.
    KeyedSubtree(key: ValueKey(language), child: languages()),
    CheckboxListTile(
      value: anonymized,
      onChanged: busy ? null : (v) => setState(() => anonymized = v!),
      title: Text(
        tr(
          'J’ai vérifié l’anonymisation et relu le contenu médical.',
          'تحققت من إزالة البيانات الشخصية وراجعت المحتوى الطبي.',
        ),
      ),
    ),
    action(
      tr(
        'Valider et publier la FAQ (démo)',
        'المصادقة ونشر الأسئلة الشائعة (عرض تجريبي)',
      ),
      Icons.publish_outlined,
      () => perform(() async {
        await flow.publishFaq(
          faqQuestion.text,
          faqAnswer.text,
          disease,
          language,
          anonymized,
        );
        if (mounted) {
          faqQuestion.clear();
          faqAnswer.clear();
          setState(() => anonymized = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr(
                  'FAQ publiée dans la démonstration locale.',
                  'تم نشر الأسئلة الشائعة في العرض المحلي.',
                ),
              ),
            ),
          );
        }
      }),
    ),
    for (final entry in store.list('faq'))
      Card(
        child: ExpansionTile(
          title: Text(entry['question'] as String),
          subtitle: Text(
            '${diseaseLabel(entry['disease'] as String)} · ${entry['language']}',
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(entry['answer'] as String),
            ),
          ],
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.route) {
      '/doctor/request' => tr('Demande attribuée', 'طلب معيّن'),
      '/doctor/context' => tr('Contexte autorisé', 'المعلومات المسموح بها'),
      '/doctor/reply' => tr('Rédiger une réponse', 'كتابة إجابة'),
      '/doctor/validation' => tr('Validation finale', 'المصادقة النهائية'),
      '/doctor/faq-validation' => tr(
        'Validation FAQ',
        'المصادقة على الأسئلة الشائعة',
      ),
      '/doctor/profile' => tr('Profil médecin', 'ملف الطبيب'),
      '/doctor/ai-draft' => tr('Assistance IA', 'مساعدة الذكاء الاصطناعي'),
      _ => tr('Espace médecin', 'فضاء الطبيب'),
    };
    final r = current;
    final List<Widget> content;
    if (widget.route == '/doctor/requests') {
      content = requestList(dashboard: true);
    } else if (widget.route == '/doctor/faq-validation') {
      content = faq();
    } else if (widget.route == '/doctor/profile') {
      content = [
        note(
          AuthService.instance.user?['email'] as String? ??
              'Compte de démonstration : ${store.doctorId == 'doctor-demo-2' ? 'PRO-2042' : 'PRO-2041'}',
          AuthService.instance.user?['email'] as String? ??
              'حساب تجريبي: ${store.doctorId == 'doctor-demo-2' ? 'PRO-2042' : 'PRO-2041'}',
          Icons.person_outline,
        ),
        note(
          AuthService.instance.user != null
              ? 'Identité vérifiée par Django. Les demandes et réponses restent locales à cette étape.'
              : 'L’identité et la vérification professionnelle réelles seront fournies par le backend.',
          AuthService.instance.user != null
              ? 'تم التحقق من الهوية عبر Django. الطلبات والردود ما زالت محلية في هذه المرحلة.'
              : 'سيتم توفير الهوية والتحقق المهني الحقيقيين من الخادم.',
        ),
        action(tr('Changer d’espace', 'تغيير الفضاء'), Icons.logout, () async {
          final navigator = Navigator.of(context);
          try {
            await store.signOut();
          } catch (_) {
            /* Access already removed. */
          }
          if (!navigator.mounted) return;
          navigator.pushNamedAndRemoveUntil('/role', (_) => false);
        }),
      ];
    } else if (r == null) {
      content = [
        Text(tr('Choisissez une demande accessible.', 'اختر طلباً متاحاً.')),
        ...requestList(),
      ];
    } else if (r['status'] == 'clôturée' &&
        [
          '/doctor/reply',
          '/doctor/validation',
          '/doctor/ai-draft',
        ].contains(widget.route)) {
      content = [
        note(
          'Demande clôturée : consultation uniquement.',
          'طلب مغلق: للاطلاع فقط.',
        ),
        ...details(r),
      ];
    } else {
      content = switch (widget.route) {
        '/doctor/context' => contextView(r),
        '/doctor/reply' => editor(r),
        '/doctor/validation' => validation(r),
        '/doctor/ai-draft' => [
          note(
            'L’IA n’est pas encore connectée. Vous pouvez rédiger une réponse directe.',
            'الذكاء الاصطناعي غير متصل بعد. يمكنك كتابة إجابة مباشرة.',
            Icons.auto_awesome_outlined,
          ),
          action(
            tr('Continuer sans IA', 'المتابعة دون ذكاء اصطناعي'),
            Icons.edit_note,
            () => open('/doctor/reply', r['id'] as String),
          ),
        ],
        _ => details(r),
      };
    }
    return MsPage(
      route: widget.route,
      title: title,
      subtitle: switch (widget.route) {
        '/doctor/requests' =>
          AuthService.instance.user != null
              ? '${AuthService.instance.user!['email']} · ${tr('Demandes encore locales', 'الطلبات ما زالت محلية')}'
              : '${store.doctorId == 'doctor-demo-2' ? 'PRO-2042' : 'PRO-2041'} · ${tr('Compte de démonstration', 'حساب تجريبي')}',
        '/doctor/reply' => tx('Sans utiliser l’IA'),
        '/doctor/faq-validation' => tx(
          'Contenu général · aucun dossier patient',
        ),
        '/doctor/ai-draft' => tx('Facultatif · invisible au patient'),
        _ =>
          r == null
              ? null
              : '${r['id']} · ${diseaseLabel(r['disease'] as String)}',
      },
      showBack: !['/doctor/requests', '/doctor/profile'].contains(widget.route),
      navKind: NavKind.doctor,
      navIndex: widget.route == '/doctor/context'
          ? 1
          : widget.route == '/doctor/faq-validation'
          ? 2
          : widget.route == '/doctor/profile'
          ? 3
          : 0,
      children: [
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ...content,
        const SizedBox(height: 16),
        Text(
          tr(
            'Démonstration locale : aucun échange avec un professionnel réel.',
            'عرض محلي: لا توجد مراسلة مع طبيب حقيقي.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
