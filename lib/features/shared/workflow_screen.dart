import '../../core/widgets/ms_page.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_request_card.dart';
import '../specs/screen_registry.dart';
import '../specs/screen_spec.dart';

import 'package:flutter/material.dart';

import '../../core/app_store.dart';
import '../../core/app_language.dart';
import '../../core/medical_workflow.dart';
import '../../core/measurement_format.dart';
import '../../core/search_text.dart';

class WorkflowScreen extends StatefulWidget {
  const WorkflowScreen({super.key, required this.route, this.questionId});
  final String route;
  final String? questionId;
  @override
  State<WorkflowScreen> createState() => _WorkflowScreenState();
}

class _WorkflowScreenState extends State<WorkflowScreen> {
  final store = AppStore.instance;
  late final flow = MedicalWorkflow(store);
  final text = TextEditingController();
  final faqQuestion = TextEditingController();
  final faqAnswer = TextEditingController();
  String? selected;
  String query = '';
  String disease = 'Diabète';
  String language = 'fr';
  String specialist = 'doctor-demo';
  bool anonymized = false;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    selected = widget.questionId;
    language = isArabic ? 'ar' : 'fr';
    if (store.role == 'moderator' && selected != null) {
      final request = flow.requests
          .where((r) => r['id'] == selected)
          .firstOrNull;
      if (request != null) disease = request['disease'] as String;
    }
    store.addListener(refresh);
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    store.removeListener(refresh);
    text.dispose();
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

  Widget button(String label, Future<void> Function() action) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: ElevatedButton(
      onPressed: busy ? null : () => perform(action),
      child: Text(label),
    ),
  );
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final patient = store.role == 'patient';
    final doctor = store.role == 'doctor';
    final moderator = store.role == 'moderator';
    var rows = patient
        ? flow.patientView()
        : moderator
        ? flow.moderatorView()
        : flow.requests;
    if (doctor) {
      rows = rows
          .where(
            (r) =>
                r['doctor'] == store.doctorId &&
                r['consent'] == true &&
                ![
                  'soumise',
                  'à préciser',
                  'rejetée',
                  'clôturée',
                ].contains(r['status']),
          )
          .toList();
    }
    final visibleRows = rows
        .where(
          (r) => matchesSearch(
            '${r['text']} ${r['id']} ${r['disease']} ${diseaseLabel(r['disease'] as String)}',
            query,
          ),
        )
        .toList();
    Map<String, dynamic>? current;
    for (final r in rows) {
      if (r['id'] == selected) current = r;
    }
    final r = current;
    final canModerate =
        r != null &&
        r['consent'] == true &&
        !['rejetée', 'répondue', 'clôturée'].contains(r['status']);
    final spec = ScreenRegistry.byRoute(widget.route);
    return MsPage(
      route: widget.route,
      title: patient
          ? widget.route == '/patient/validated-answer'
                ? tx('Réponse médicale')
                : tr('Mes demandes', 'طلباتي')
          : widget.route == '/moderator/request'
          ? r == null
                ? tr('Demandes', 'الطلبات')
                : '${tr('Demande', 'طلب')} ${r['id']}'
          : widget.route == '/moderator/activity'
          ? tr('Profil modérateur', 'ملف المشرف')
          : tx(spec.title),
      subtitle: r == null ? null : r['id'] as String,
      showBack: widget.route != '/moderator/queue',
      navKind: patient ? NavKind.patient : NavKind.moderator,
      navIndex: patient
          ? 2
          : widget.route == '/moderator/queue'
          ? 0
          : widget.route == '/moderator/activity'
          ? 3
          : 1,
      children: [
        if (widget.route == '/moderator/queue') ...[
          MsInfoCard(
            title: tx('Vous orientez, vous ne diagnostiquez pas.'),
            subtitle: tx('Vue limitée aux informations nécessaires.'),
          ),
          const SizedBox(height: 12),
          MsStatRow(
            items: [
              for (final entry in [
                ('soumise', 'À qualifier'),
                ('à préciser', 'À préciser'),
                ('affectée', 'Affectées'),
              ])
                SpecItem(
                  title: entry.$2,
                  value: '${rows.where((r) => r['status'] == entry.$1).length}',
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: tx('Rechercher une demande'),
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 12),
        ],
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (rows.isEmpty)
          Text(tr('Aucune demande accessible.', 'لا توجد طلبات متاحة.')),
        if (widget.route == '/moderator/queue' &&
            rows.isNotEmpty &&
            visibleRows.isEmpty)
          MsInfoCard(
            subtitle: tr(
              'Aucune demande ne correspond à la recherche.',
              'لا يوجد طلب يطابق البحث.',
            ),
          ),
        if ((r == null || widget.route == '/moderator/queue') &&
            widget.route != '/moderator/activity')
          for (final request in visibleRows.reversed)
            MsRequestCard(
              id: request['id'] as String,
              question: request['text'] as String,
              disease: request['disease'] as String,
              status: tx(request['status'] as String),
              onTap: () {
                if (moderator) {
                  Navigator.of(
                    context,
                  ).pushNamed('/moderator/request', arguments: request['id']);
                } else {
                  setState(() {
                    selected = request['id'] as String;
                    text.clear();
                    disease = request['disease'] as String;
                  });
                }
              },
            ),
        if (r != null &&
            widget.route != '/moderator/activity' &&
            widget.route != '/moderator/queue') ...[
          Text(
            '${r['id']} • ${tx(r['status'] as String)}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          MsCard(
            border: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx('Question du patient'),
                  style: const TextStyle(fontSize: 11),
                ),
                const SizedBox(height: 8),
                Text(
                  r['text'] as String,
                  style: const TextStyle(color: Color(0xFF0B111B)),
                ),
                const SizedBox(height: 8),
                MsPill(label: diseaseLabel(r['disease'] as String)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (doctor) ...[
            Text(
              tr(
                'Contexte autorisé : mesures explicitement jointes',
                'المعلومات المسموح بها: القياسات المرفقة صراحة',
              ),
            ),
            for (final measure in r['measures'] as List)
              ListTile(
                title: Text(
                  measurementLabel(Map<String, dynamic>.from(measure as Map)),
                ),
                subtitle: Text(
                  '${measure['date']} • ${tx(measure['context'] as String?)}',
                ),
              ),
            const SizedBox(height: 12),
            Text(
              tr(
                'Réponse directe ou traduction relue (brouillon invisible au patient)',
                'إجابة مباشرة أو ترجمة مراجعة (مسودة لا يراها المريض)',
              ),
            ),
            DropdownButton<String>(
              isExpanded: true,
              value: language,
              items: [
                DropdownMenuItem(value: 'fr', child: Text('Français')),
                DropdownMenuItem(value: 'ar', child: Text('العربية')),
              ],
              onChanged: (v) => setState(() => language = v!),
            ),
            TextField(
              controller: text,
              minLines: 4,
              maxLines: 10,
              decoration: InputDecoration(
                labelText: tr('Version à préparer', 'النص المراد تحضيره'),
              ),
            ),
            button(
              tr('Enregistrer une nouvelle version', 'حفظ نسخة جديدة'),
              () => flow.draft(r['id'] as String, text.text, language),
            ),
            if ((r['draft'] as String).isNotEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${tr('Version exacte', 'النسخة الدقيقة')} ${r['revision']} (${r['draftLanguage']})\n${r['draft']}',
                  ),
                ),
              ),
              button(
                tr(
                  'Valider cette version et la rendre visible (démo)',
                  'المصادقة على هذه النسخة وعرضها (عرض تجريبي)',
                ),
                () async {
                  if (text.text.trim() != r['draft'] ||
                      language != r['draftLanguage']) {
                    throw StateError(
                      'Enregistrez les modifications avant validation.',
                    );
                  }
                  await flow.validate(
                    r['id'] as String,
                    r['revision'] as int,
                    r['draft'] as String,
                  );
                },
              ),
            ],
            Text(
              tr(
                'L’assistance IA reste facultative et non connectée ; la réponse directe fonctionne.',
                'مساعدة الذكاء الاصطناعي اختيارية وغير متصلة؛ الإجابة المباشرة متاحة.',
              ),
            ),
          ],
          if (moderator) ...[
            if (widget.route == '/moderator/request' && canModerate) ...[
              MsInfoCard(
                title: tx('Vue minimisée'),
                subtitle: tx('Pas d’accès au dossier médical complet.'),
              ),
              const SizedBox(height: 12),
              for (final entry in [
                ('Demander précision', '/moderator/clarify'),
                ('Affecter', '/moderator/assign'),
                ('Rejeter', '/moderator/reject'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFFE6ECF3)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onPressed: () =>
                        Navigator.of(context)
                            .pushNamed(entry.$2, arguments: r['id']),
                    child: Text(tx(entry.$1)),
                  ),
                ),
            ],
            if (r['consent'] == true)
              ExpansionTile(
                title: Text(tr('Préparer la FAQ', 'إعداد الأسئلة الشائعة')),
                children: [
                  Text(
                    tr(
                      'Préparer un contenu FAQ anonymisé, sans publication',
                      'إعداد محتوى عام دون بيانات شخصية ودون نشر',
                    ),
                  ),
                  TextField(
                    controller: faqQuestion,
                    decoration: InputDecoration(
                      labelText: tr('Question générale', 'سؤال عام'),
                    ),
                  ),
                  TextField(
                    controller: faqAnswer,
                    decoration: InputDecoration(
                      labelText: tr('Proposition générale', 'اقتراح عام'),
                    ),
                  ),
                  CheckboxListTile(
                    value: anonymized,
                    onChanged: (v) => setState(() => anonymized = v!),
                    title: Text(
                      tr(
                        'Anonymisation vérifiée ; contenu à valider par le médecin',
                        'تم التحقق من إزالة البيانات الشخصية؛ المحتوى يحتاج مصادقة الطبيب',
                      ),
                    ),
                  ),
                  button(
                    tr(
                      'Enregistrer la préparation FAQ',
                      'حفظ إعداد الأسئلة الشائعة',
                    ),
                    () => flow.prepareFaq(
                      faqQuestion.text,
                      faqAnswer.text,
                      disease,
                      language,
                      anonymized,
                    ),
                  ),
                ],
              ),
            if (widget.route == '/moderator/assign' && canModerate)
              Column(
                children: [
                  MsInfoCard(
                    title: tr(
                      'Spécialistes de démonstration',
                      'أطباء تجريبيون',
                    ),
                    subtitle: tr(
                      'Sélectionnez un spécialiste pour continuer l’affectation.',
                      'اختر طبيباً مختصاً لمتابعة تعيين الطلب.',
                    ),
                  ),
                  for (final id in ['doctor-demo', 'doctor-demo-2'])
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          child: Text(id == 'doctor-demo' ? 'P1' : 'P2'),
                        ),
                        title: Text(
                          '${tx('Médecin démo')} · ${id == 'doctor-demo' ? 'PRO-2041' : 'PRO-2042'}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: Icon(
                          specialist == id
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                        ),
                        onTap: busy
                            ? null
                            : () => setState(() => specialist = id),
                      ),
                    ),
                ],
              ),
            if (canModerate)
              ExpansionTile(
                title: Text(tr('Catégorisation', 'تصنيف')),
                children: [
                  DropdownButton<String>(
                    isExpanded: true,
                    value: disease,
                    items: [
                      for (final d in ['Diabète', 'Hypertension', 'Asthme'])
                        DropdownMenuItem(
                          value: d,
                          child: Text(diseaseLabel(d)),
                        ),
                    ],
                    onChanged: (v) => setState(() => disease = v!),
                  ),
                  button(
                    tr('Catégoriser la demande', 'تصنيف الطلب'),
                    () => flow.categorize(r['id'] as String, disease),
                  ),
                ],
              ),
            Text(
              tr(
                'Vue minimisée : question, pathologie et statut uniquement.',
                'عرض محدود: السؤال والمرض والحالة فقط.',
              ),
            ),
            if (canModerate &&
                [
                  '/moderator/clarify',
                  '/moderator/reject',
                ].contains(widget.route))
              TextField(
                controller: text,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: tr(
                    'Précision demandée / motif de rejet',
                    'طلب توضيح / سبب الرفض',
                  ),
                ),
              ),
            if (widget.route == '/moderator/clarify' && canModerate)
              button(
                tr('Demander une précision', 'طلب توضيح'),
                () => flow.moderate(r['id'] as String, 'à préciser', text.text),
              ),
            if (widget.route == '/moderator/reject' && canModerate)
              button(
                tr('Rejeter avec motif', 'رفض مع ذكر السبب'),
                () => flow.moderate(r['id'] as String, 'rejetée', text.text),
              ),
            if (widget.route == '/moderator/assign' && canModerate)
              button(
                tr(
                  'Affecter / réaffecter au médecin démo',
                  'تعيين / إعادة تعيين للطبيب التجريبي',
                ),
                () => flow.moderate(r['id'] as String, 'affectée', specialist),
              ),
          ],
          if (patient) ...[
            if (r['approved'] is Map &&
                (r['approved'] as Map)['language'] == (isArabic ? 'ar' : 'fr'))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${tr('Réponse validée', 'إجابة مصادق عليها')}\n${(r['approved'] as Map)['text']}',
                  ),
                ),
              )
            else
              Text(
                tr(
                  'Aucune réponse validée disponible dans votre langue.',
                  'لا توجد إجابة مصادق عليها بلغتك.',
                ),
              ),
            if (r['status'] == 'à préciser') ...[
              TextField(
                controller: text,
                decoration: InputDecoration(
                  labelText: tr('Votre précision', 'توضيحك'),
                ),
              ),
              button(
                tr('Envoyer la précision (démo)', 'إرسال التوضيح (عرض تجريبي)'),
                () => flow.clarify(r['id'] as String, text.text),
              ),
            ],
            button(
              tr('Révoquer le consentement', 'سحب الموافقة'),
              () => flow.revoke(r['id'] as String),
            ),
            if (r['status'] == 'répondue')
              button(
                tr('Clôturer la demande', 'إغلاق الطلب'),
                () => flow.close(r['id'] as String),
              ),
          ],
          Text(tr('Journal des statuts', 'سجل الحالات')),
          for (final e in r['events'] as List)
            ListTile(
              title: Text(
                '${tx(e['status'] as String)} • ${e['userContent'] == true ? e['detail'] : tx(e['detail'] as String)}',
              ),
              subtitle: Text(e['at'] as String),
            ),
        ],
        if (widget.route == '/moderator/activity') ...[
          MsInfoCard(
            title: tr(
              'Modérateur · compte de démonstration',
              'مشرف · حساب تجريبي',
            ),
            subtitle: tr('Mode démonstration', 'الوضع التجريبي'),
          ),
          const SizedBox(height: 16),
          Text(tr('Historique d’activité', 'سجل النشاط')),
          if (rows.isEmpty)
            Text(tr('Aucune activité disponible.', 'لا يوجد نشاط متاح.')),
          for (final request in rows.reversed)
            MsCard(
              border: true,
              child: Column(
                children: [
                  Text(request['id'] as String),
                  for (final e in (request['events'] as List).where(
                    (e) => e['actor'] == 'moderator',
                  ))
                    ListTile(
                      leading: const Icon(Icons.history, size: 20),
                      title: Text(tx(e['status'] as String)),
                      subtitle: Text(
                        '${e['at']}\n${e['userContent'] == true ? e['detail'] : tx(e['detail'] as String)}',
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          MsInfoCard(
            title: tx('Session protégée par 2FA'),
            subtitle: tx(
              'Les actions sont liées à votre identifiant modérateur.',
            ),
          ),
        ],
        if (doctor)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pushNamed('/doctor/faq-validation'),
            child: Text(tr('Préparer la FAQ', 'إعداد الأسئلة الشائعة')),
          ),
        if (doctor && widget.route == '/doctor/faq-validation') ...[
          for (final proposal in store.list('faqPrepared'))
            Card(
              child: ListTile(
                title: Text(proposal['question'] as String),
                subtitle: Text(
                  tr(
                    'Proposition du modérateur • non publiée',
                    'اقتراح المشرف • غير منشور',
                  ),
                ),
                onTap: () => setState(() {
                  faqQuestion.text = proposal['question'] as String;
                  faqAnswer.text = proposal['answer'] as String;
                  disease = proposal['disease'] as String;
                  language = proposal['language'] as String;
                  anonymized = false;
                }),
              ),
            ),
          Text(
            tr(
              'Publication FAQ distincte de la réponse privée',
              'نشر الأسئلة الشائعة منفصل عن الإجابة الخاصة',
            ),
          ),
          TextField(
            controller: faqQuestion,
            decoration: InputDecoration(
              labelText: tr(
                'Question générale anonymisée',
                'سؤال عام دون بيانات شخصية',
              ),
            ),
          ),
          TextField(
            controller: faqAnswer,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: tr(
                'Réponse générale à valider',
                'إجابة عامة للمصادقة',
              ),
            ),
          ),
          DropdownButton<String>(
            isExpanded: true,
            value: disease,
            items: [
              for (final d in ['Diabète', 'Hypertension', 'Asthme'])
                DropdownMenuItem(value: d, child: Text(diseaseLabel(d))),
            ],
            onChanged: (v) => setState(() => disease = v!),
          ),
          DropdownButton<String>(
            isExpanded: true,
            value: language,
            items: const [
              DropdownMenuItem(value: 'fr', child: Text('Français')),
              DropdownMenuItem(value: 'ar', child: Text('العربية')),
            ],
            onChanged: (v) => setState(() => language = v!),
          ),
          CheckboxListTile(
            value: anonymized,
            onChanged: (v) => setState(() => anonymized = v!),
            title: Text(
              tr(
                'J’ai vérifié l’absence de toute donnée identifiante et validé le contenu médical.',
                'تحققت من غياب البيانات الشخصية وصادقت على المحتوى الطبي.',
              ),
            ),
          ),
          button(
            tr(
              'Valider et publier la FAQ (démo)',
              'المصادقة ونشر الأسئلة الشائعة (عرض تجريبي)',
            ),
            () => flow.publishFaq(
              faqQuestion.text,
              faqAnswer.text,
              disease,
              language,
              anonymized,
            ),
          ),
        ],
      ],
    );
  }
}
