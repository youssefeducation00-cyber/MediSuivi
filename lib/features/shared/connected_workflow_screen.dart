import 'dart:async';

import '../../core/widgets/ms_search_field.dart';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/auth_service.dart';
import '../../core/medical_api.dart';
import '../../core/measurement_format.dart';
import '../../core/search_text.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_page.dart';
import '../../core/widgets/ms_request_card.dart';
import '../specs/screen_spec.dart';
import 'reference_library_screen.dart';
import 'private_conversation_screen.dart';
import 'message_text.dart';

/// The connected workflow never trusts the demo/local dossier for approvals,
/// assignment, specialist identity or access to attachments.
class ConnectedWorkflowScreen extends StatefulWidget {
  const ConnectedWorkflowScreen({
    super.key,
    required this.route,
    this.questionId,
  });
  final String route;
  final String? questionId;
  @override
  State<ConnectedWorkflowScreen> createState() =>
      _ConnectedWorkflowScreenState();
}

class _ConnectedWorkflowScreenState extends State<ConnectedWorkflowScreen>
    with WidgetsBindingObserver {
  final api = MedicalApi();
  final reply = TextEditingController();
  final reason = TextEditingController();
  List<Map<String, dynamic>> rows = [],
      diseases = [],
      specialists = [],
      proposals = [];
  Map<String, dynamic>? question, contextData;
  bool loading = true, busy = false, dirty = false;
  String? error;
  int generation = 0;
  int? category, specialist, editorRevision;
  String? specialty;
  Timer? queueRefresh;
  bool refreshingQueue = false;
  List<String> get specialties =>
      specialists
          .map((s) => (s['specialty'] as String? ?? '').trim())
          .where((name) => name.isNotEmpty)
          .fold(<String>[], (names, name) {
            if (!names.any(
              (existing) => existing.toLowerCase() == name.toLowerCase(),
            )) {
              names.add(name);
            }
            return names;
          })
        ..sort();
  String filter = 'all', query = '';
  int? diseaseFilter;
  String sortOrder = 'oldest';
  final attested = <int>{};
  bool get patient => AppStore.instance.role == 'patient';
  bool get doctor => AppStore.instance.role == 'doctor';
  bool get moderator => AppStore.instance.role == 'moderator';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    if (doctor &&
        widget.route != '/doctor/profile' &&
        widget.route != '/doctor/faq-validation') {
      queueRefresh = Timer.periodic(const Duration(seconds: 2), (_) async {
        if (busy ||
            loading ||
            refreshingQueue ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        if (widget.questionId == null || question?['status'] == 'broadcast') {
          refreshingQueue = true;
          try {
            await load(quiet: true);
          } finally {
            refreshingQueue = false;
          }
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) load();
  }

  @override
  void dispose() {
    generation++;
    queueRefresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    reply.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> load({bool resetEditor = false, bool quiet = false}) async {
    final ticket = ++generation;
    if (!quiet) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final catalog = quiet
          ? diseases
          : widget.route == '/doctor/profile' ||
                widget.route == '/moderator/activity'
          ? <Map<String, dynamic>>[]
          : await api.catalog();
      List<Map<String, dynamic>> questions = [], directory = [], faq = [];
      Map<String, dynamic>? detail, data;
      if (widget.route == '/doctor/faq-validation') {
        faq = await api.proposals();
      } else if (widget.route == '/patient/notifications') {
        questions = await api.auth.apiList('questions/notifications');
      } else if (widget.route != '/doctor/profile') {
        if (widget.questionId == null) {
          questions = await api.questions(
            unconsultedOnly: moderator && widget.route == '/moderator/queue',
          );
        } else {
          detail = await api.question(widget.questionId!);
          if (doctor && detail['status'] != 'broadcast') {
            data = await api.context(widget.questionId!);
          }
          if (moderator &&
              detail['consent'] == true &&
              !['rejected', 'answered', 'closed'].contains(detail['status'])) {
            directory = (await api.specialists())
                .where((s) => s['available'] == true)
                .toList();
          }
        }
      }
      if (!mounted || ticket != generation) return;
      setState(() {
        error = null;
        diseases = catalog;
        rows = questions;
        question = detail;
        contextData = data;
        specialists = directory;
        proposals = faq;
        // An attestation belongs to the exact version shown before refresh.
        attested.clear();
        category = detail?['disease'] as int?;
        if (!specialists.any((s) => s['id'] == specialist)) specialist = null;
        if (!specialties.contains(specialty)) specialty = null;
        if (resetEditor || !dirty) {
          final draft = data?['draft'] as Map?;
          reply.text = detail?['status'] == 'review'
              ? (draft?['text'] as String? ?? '')
              : '';
          editorRevision = detail?['revision'] as int?;
          dirty = false;
        }
      });
    } catch (e) {
      if (mounted && ticket == generation) {
        setState(() {
          error = uiError(e);
          // A failed permission/refresh never leaves cached medical data visible.
          rows = [];
          question = null;
          contextData = null;
          proposals = [];
          specialists = [];
        });
      }
    } finally {
      if (mounted && ticket == generation) setState(() => loading = false);
    }
  }

  Future<void> perform(
    Future<void> Function() operation, {
    bool resetEditor = false,
    bool refreshOnFailure = false,
  }) async {
    if (busy || loading) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await operation();
      if (!mounted) return;
      await load(resetEditor: resetEditor);
      if (mounted && error == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Action effectuée.', 'تمت العملية.'))),
        );
      }
    } catch (e) {
      if (mounted && refreshOnFailure) await load();
      if (mounted) {
        setState(() {
          error = uiError(e);
          if (!refreshOnFailure &&
              e is AuthFailure &&
              [401, 403, 404].contains(e.status)) {
            question = null;
            contextData = null;
            rows = [];
            proposals = [];
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Map<String, dynamic>> transition(
    String id,
    String operation,
    Map<String, dynamic> data,
  ) => api.transition(id, operation, {
    ...data,
    if (operation == 'moderate' || operation == 'draft')
      'expected_revision': operation == 'draft'
          ? editorRevision
          : question?['revision'],
  });

  Future<void> claim(Map<String, dynamic> row) async {
    await api.transition(row['id'] as String, 'claim', {
      'expected_revision': row['revision'],
    });
  }

  String diseaseName(dynamic id) => diseaseLabel(
    diseases.where((d) => d['id'] == id).firstOrNull?['name_fr'] as String? ??
        '',
  );
  String status(dynamic code) => code == 'broadcast'
      ? tr('Transmise à la spécialité', 'أُرسلت إلى التخصص')
      : tx(MedicalApi.statusLabels[code] ?? code.toString());
  String date(dynamic raw) {
    final value = DateTime.tryParse('$raw')?.toLocal();
    return value == null
        ? ''
        : '${MaterialLocalizations.of(context).formatMediumDate(value)} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(value))}';
  }

  Widget action(
    String label,
    Future<void> Function() operation, {
    bool danger = false,
    bool enabled = true,
    bool resetEditor = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: OutlinedButton(
      onPressed: busy || loading || !enabled
          ? null
          : () => perform(operation, resetEditor: resetEditor),
      style: danger
          ? OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            )
          : null,
      child: Text(label),
    ),
  );
  Future<void> open(Map<String, dynamic> row) async {
    await Navigator.of(context).pushNamed<void>(
      patient
          ? '/patient/validated-answer'
          : doctor
          ? (widget.route == '/doctor/context'
                ? '/doctor/context'
                : '/doctor/request')
          : '/moderator/request',
      arguments: row['id'],
    );
    if (mounted &&
        (doctor || (moderator && widget.route == '/moderator/queue'))) {
      await load();
    }
  }

  Future<void> download(Map document, String path) async {
    final bytes = await api.auth.apiDownload(path);
    var name = '${document['text'] ?? document['label'] ?? 'document'}'
        .split(RegExp(r'[/\\]'))
        .last;
    if (!name.contains('.')) {
      name += bytes.length > 4 && bytes[0] == 0x25 ? '.pdf' : '.jpg';
    }
    await FilePicker.saveFile(fileName: name, bytes: bytes);
  }

  Future<void> prepareFaq(Map<String, dynamic> q) async {
    final questionText = TextEditingController(),
        answerText = TextEditingController(),
        synonyms = TextEditingController();
    var accepted = false;
    var lang = isArabic ? 'ar' : 'fr';
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(
            tr(
              'Préparer une FAQ anonymisée',
              'إعداد سؤال شائع دون بيانات شخصية',
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr(
                    'Rédigez un contenu général distinct de l’échange privé. Le médecin le validera avant publication.',
                    'اكتب محتوى عاما منفصلا عن المحادثة الخاصة. سيصادق عليه الطبيب قبل نشره.',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: questionText,
                  onChanged: (_) => update(() {}),
                  maxLength: 4000,
                  decoration: InputDecoration(
                    labelText: tr('Question générale', 'سؤال عام'),
                  ),
                ),
                TextField(
                  controller: answerText,
                  onChanged: (_) => update(() {}),
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 12000,
                  decoration: InputDecoration(
                    labelText: tr('Proposition générale', 'اقتراح عام'),
                  ),
                ),
                TextField(
                  controller: synonyms,
                  maxLength: 500,
                  decoration: InputDecoration(
                    labelText: tr(
                      'Synonymes / mots-clés séparés par une virgule',
                      'مرادفات / كلمات مفتاحية تفصل بينها فاصلة',
                    ),
                  ),
                ),
                DropdownButton<String>(
                  isExpanded: true,
                  value: lang,
                  items: const [
                    DropdownMenuItem(value: 'fr', child: Text('Français')),
                    DropdownMenuItem(value: 'ar', child: Text('العربية')),
                  ],
                  onChanged: (v) => update(() => lang = v!),
                ),
                CheckboxListTile(
                  value: accepted,
                  onChanged: (v) => update(() => accepted = v!),
                  title: Text(
                    tr(
                      'J’ai retiré toute information permettant d’identifier une personne.',
                      'أزلت كل معلومة تسمح بتحديد هوية أي شخص.',
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tx('Annuler')),
            ),
            FilledButton(
              onPressed:
                  !accepted ||
                      questionText.text.trim().isEmpty ||
                      answerText.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, {
                      'disease': q['disease'],
                      'question': questionText.text.trim(),
                      'answer': answerText.text.trim(),
                      'language': lang,
                      'anonymized': true,
                      'synonyms': synonyms.text
                          .split(RegExp('[,،]'))
                          .map((s) => s.trim())
                          .where((s) => s.isNotEmpty)
                          .toList(),
                    }),
              child: Text(tr('Transmettre pour validation', 'إرسال للمصادقة')),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), () {
      questionText.dispose();
      answerText.dispose();
      synonyms.dispose();
    });
    if (result != null) await api.prepareFaq(q['id'] as String, result);
  }

  List<Widget> requestList() {
    final visible = rows
        .where(
          (row) =>
              (filter == 'all'
                  ? row['status'] != 'rejected'
                  : row['status'] == filter) &&
              (diseaseFilter == null || row['disease'] == diseaseFilter) &&
              matchesSearch(
                '${row['id']} ${row['text']} ${diseaseName(row['disease'])}',
                query,
              ),
        )
        .toList();
    visible.sort((a, b) {
      if (sortOrder == 'status') {
        const order = [
          'submitted',
          'clarification',
          'broadcast',
          'assigned',
          'review',
          'answered',
          'rejected',
          'closed',
        ];
        final comparison = order
            .indexOf(a['status'])
            .compareTo(order.indexOf(b['status']));
        if (comparison != 0) return comparison;
      }
      final comparison = (a['created_at'] as String? ?? '').compareTo(
        b['created_at'] as String? ?? '',
      );
      return sortOrder == 'newest' ? -comparison : comparison;
    });
    return [
      ExpansionTile(
        title: Text(tr('Recherche et pathologie', 'البحث والمرض')),
        children: [
          DropdownButtonFormField<String>(
            initialValue: sortOrder,
            decoration: InputDecoration(
              labelText: tr('Tri pour traitement', 'ترتيب المعالجة'),
            ),
            items: [
              DropdownMenuItem(
                value: 'oldest',
                child: Text(tr('Plus anciennes en premier', 'الأقدم أولاً')),
              ),
              DropdownMenuItem(
                value: 'newest',
                child: Text(tr('Plus récentes en premier', 'الأحدث أولاً')),
              ),
              DropdownMenuItem(
                value: 'status',
                child: Text(tr('Par statut', 'حسب الحالة')),
              ),
            ],
            onChanged: (v) => setState(() => sortOrder = v!),
          ),

          MsSearchField(
            value: query,
            label: tr('Rechercher une demande', 'البحث عن طلب'),
            onChanged: (value) => setState(() => query = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: diseaseFilter,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Pathologie', 'المرض')),
            items: [
              DropdownMenuItem<int>(value: null, child: Text(tx('Tout'))),
              for (final d in diseases)
                DropdownMenuItem(
                  value: d['id'] as int,
                  child: Text(diseaseName(d['id'])),
                ),
            ],
            onChanged: (value) => setState(() => diseaseFilter = value),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Text('${visible.length} / ${rows.length} ${tr('demandes', 'طلبات')}'),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final code in [
            'all',
            'submitted',
            'clarification',
            'broadcast',
            'assigned',
            'review',
            'answered',
            'rejected',
            'closed',
          ])
            if (code == 'all' ||
                code == filter ||
                rows.any((r) => r['status'] == code))
              ChoiceChip(
                label: Text(code == 'all' ? tx('Tout') : status(code)),
                labelStyle: code == 'rejected'
                    ? const TextStyle(color: AppColors.danger)
                    : null,
                backgroundColor: code == 'rejected' ? AppColors.rose : null,
                selectedColor: code == 'rejected' ? AppColors.rose : null,
                checkmarkColor: code == 'rejected' ? AppColors.danger : null,
                side: code == 'rejected'
                    ? const BorderSide(color: AppColors.danger)
                    : null,
                selected: filter == code,
                onSelected: (_) => setState(() => filter = code),
              ),
        ],
      ),
      const SizedBox(height: 16),
      if (visible.isEmpty)
        MsEmptyState(
          icon: Icons.inbox_outlined,
          title: rows.isEmpty
              ? tr('Aucune demande accessible.', 'لا توجد طلبات متاحة.')
              : tr(
                  'Aucune demande ne correspond aux filtres.',
                  'لا توجد طلبات تطابق المرشحات.',
                ),
          subtitle: tr(
            'Actualisez pour retrouver les demandes de votre compte.',
            'حدث الصفحة للاطلاع على طلبات حسابك.',
          ),
        ),
      for (final row in visible)
        MsRequestCard(
          id: row['id'] as String,
          question: row['text'] as String,
          disease:
              diseases
                      .where((d) => d['id'] == row['disease'])
                      .firstOrNull?['name_fr']
                  as String? ??
              '',
          status: status(row['status']),
          rejected: row['status'] == 'rejected',
          onTap: () => open(row),
          trailing: doctor && row['status'] == 'broadcast'
              ? Tooltip(
                  message: tr('Prendre en charge', 'تولي الطلب'),
                  child: Checkbox(
                    semanticLabel: tr('Prendre en charge', 'تولي الطلب'),
                    value: false,
                    onChanged: busy || loading
                        ? null
                        : (_) =>
                              perform(() => claim(row), refreshOnFailure: true),
                  ),
                )
              : null,
        ),
      if (patient)
        action(tr('Poser une question', 'طرح سؤال'), () async {
          await Navigator.of(context).pushNamed('/patient/ask');
        }),
    ];
  }

  List<Widget> detail(Map<String, dynamic> q) {
    final id = q['id'] as String;
    final approved = q['approved'] as Map?;
    final terminal = ['rejected', 'answered', 'closed'].contains(q['status']);
    return [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          MsPill(label: diseaseName(q['disease'])),
          MsPill(label: status(q['status']), danger: q['status'] == 'rejected'),
        ],
      ),
      const SizedBox(height: 16),
      MsCard(
        child: SelectableText(
          q['text'] as String,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      const SizedBox(height: 16),
      if ((patient || doctor) &&
          q['consent'] == true &&
          q['revoked_at'] == null &&
          ['answered', 'closed'].contains(q['status']))
        TextButton.icon(
          icon: const Icon(Icons.lock_outline),
          label: Text(tr('Conversation privée', 'محادثة خاصة')),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PrivateConversationScreen(
                questionId: id,
                senderRole: patient ? 'patient' : 'specialist',
                readOnly: q['status'] == 'closed',
              ),
            ),
          ),
        ),
      if (moderator) ...[
        Text(
          '${tr('Questions de ce patient', 'أسئلة هذا المريض')} : ${q['patient_question_count'] ?? '—'}',
        ),
        action(
          tr('Suspendre le compte patient', 'تعليق حساب المريض'),
          () async {
            final detail = TextEditingController();
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(tr('Suspendre le compte', 'تعليق الحساب')),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tr(
                        'Le patient ne pourra plus se connecter. Son historique sera conservé. La réactivation se fait par l’administration.',
                        'لن يتمكن المريض من الدخول. سيُحفظ السجل وتتم إعادة التفعيل من الإدارة.',
                      ),
                    ),
                    TextField(
                      controller: detail,
                      maxLength: 4000,
                      decoration: InputDecoration(
                        labelText: tr('Motif obligatoire *', 'السبب *'),
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(tx('Annuler')),
                  ),
                  TextButton(
                    onPressed: () {
                      if (detail.text.trim().isNotEmpty) {
                        Navigator.pop(ctx, true);
                      }
                    },
                    child: Text(tr('Suspendre', 'تعليق')),
                  ),
                ],
              ),
            );
            final motivation = detail.text.trim();
            // Dialog controllers are released after its closing animation.
            Future.delayed(const Duration(seconds: 1), detail.dispose);
            if (confirmed == true) {
              await api.transition(id, 'suspend-patient', {
                'detail': motivation,
              });
            }
          },
          danger: true,
          enabled: q['patient_active'] == true,
        ),
        if (q['patient_active'] == false)
          Text(tr('Compte patient suspendu', 'حساب المريض معلق')),
      ],
      if (doctor &&
          contextData?['patient_context'] is Map &&
          (contextData!['patient_context'] as Map).isNotEmpty)
        MsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'Contexte patient joint à la question',
                  'معلومات المريض المرفقة بالسؤال',
                ),
              ),
              Text(
                '${tr('Âge', 'العمر')} : ${contextData!['patient_context']['age'] ?? '—'}',
              ),
              Text(
                '${tr('Sexe', 'الجنس')} : ${contextData!['patient_context']['sex'] ?? '—'}',
              ),
              if (contextData!['patient_context']['no_known_allergies'] == true)
                Text(tr('Aucune allergie connue', 'لا توجد حساسية معروفة')),
              for (final h
                  in contextData!['patient_context']['history'] as List? ?? [])
                Text('${h['label']} : ${h['note'] ?? ''}'),
              for (final t
                  in contextData!['patient_context']['treatments'] as List? ??
                      [])
                Text('${t['text'] ?? t['name'] ?? ''}'),
            ],
          ),
        ),
      if (patient) ...[
        if (approved != null &&
            approved['revision'] == q['revision'] &&
            ['answered', 'closed'].contains(q['status']) &&
            q['consent'] == true)
          MsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'Réponse validée par le médecin',
                    'إجابة صادق عليها الطبيب',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${tr('Version', 'نسخة')} ${approved['revision']} · ${date(approved['validated_at'])}',
                ),
                const SizedBox(height: 12),
                MessageText(
                  key: ValueKey((id, approved['revision'], isArabic)),
                  questionId: id,
                  original: approved['text'] as String,
                  revision: approved['revision'] as int,
                  patient: true,
                ),
              ],
            ),
          )
        else
          MsInfoCard(
            subtitle: tr(
              'En attente de la réponse du médecin.',
              'بانتظار رد الطبيب.',
            ),
          ),
        if (q['status'] == 'clarification' && q['consent'] == true) ...[
          TextField(
            controller: reason,
            minLines: 2,
            maxLines: 5,
            maxLength: 4000,
            decoration: InputDecoration(
              labelText: tr('Votre précision', 'توضيحك'),
            ),
          ),
          action(tr('Envoyer la précision', 'إرسال التوضيح'), () async {
            await transition(id, 'clarify', {'text': reason.text.trim()});
            reason.clear();
          }),
        ],
        if (q['consent'] == true)
          action(tr('Révoquer le consentement', 'سحب الموافقة'), () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(
                  tr(
                    'Retirer le partage de cette demande ?',
                    'سحب مشاركة هذا الطلب؟',
                  ),
                ),
                content: Text(
                  tr(
                    'Le médecin ne pourra plus accéder aux pièces jointes ni publier de réponse pour cette demande.',
                    'لن يتمكن الطبيب من الاطلاع على المرفقات أو نشر إجابة لهذا الطلب.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(tx('Annuler')),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(tr('Révoquer', 'سحب الموافقة')),
                  ),
                ],
              ),
            );
            if (confirmed == true) await transition(id, 'revoke', {});
          }, danger: true),
        if (q['consent'] != true)
          MsInfoCard(
            subtitle: tr(
              'Consentement révoqué. Le partage de cette demande est fermé.',
              'سحبت الموافقة. مشاركة هذا الطلب مغلقة.',
            ),
          ),
        if (q['status'] == 'answered')
          action(tr('Clôturer la demande', 'إغلاق الطلب'), () async {
            await transition(id, 'close', {});
          }),
      ],
      if (moderator) ...[
        MsInfoCard(
          title: tx('Vue minimisée'),
          subtitle: tr(
            'Les mesures, documents et brouillons médicaux ne sont pas accessibles à la modération.',
            'القياسات والوثائق والمسودات الطبية غير متاحة للإشراف.',
          ),
        ),
        if (!terminal && q['consent'] == true) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            key: ValueKey('category-${q['id']}-${q['revision']}'),
            initialValue: category,
            isExpanded: true,
            itemHeight: null,
            decoration: InputDecoration(labelText: tr('Catégorie', 'التصنيف')),
            items: [
              for (final d in diseases)
                DropdownMenuItem(
                  value: d['id'] as int,
                  child: Text(diseaseName(d['id'])),
                ),
            ],
            onChanged: busy ? null : (v) => setState(() => category = v),
          ),
          action(tr('Enregistrer la catégorie', 'حفظ التصنيف'), () async {
            await transition(id, 'moderate', {
              'operation': 'categorize',
              'disease_id': category,
            });
          }),
          TextField(
            controller: reason,
            minLines: 2,
            maxLines: 5,
            maxLength: 4000,
            decoration: InputDecoration(
              labelText: tr(
                'Précision demandée / motif de rejet',
                'طلب توضيح / سبب الرفض',
              ),
            ),
          ),
          action(tr('Demander une précision', 'طلب توضيح'), () async {
            await transition(id, 'moderate', {
              'operation': 'clarify',
              'detail': reason.text.trim(),
            });
            reason.clear();
          }),
          action(tr('Rejeter avec ce motif', 'الرفض بهذا السبب'), () async {
            await transition(id, 'moderate', {
              'operation': 'reject',
              'detail': reason.text.trim(),
            });
          }, danger: true),
          const SizedBox(height: 16),
          if (q['specialty_sharing_consent'] == true &&
              specialties.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              key: ValueKey('specialty-$specialty'),
              initialValue: specialty,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: tr('Spécialité', 'التخصص'),
              ),
              items: [
                for (final name in specialties)
                  DropdownMenuItem(value: name, child: Text(name)),
              ],
              onChanged: busy
                  ? null
                  : (value) => setState(() => specialty = value),
            ),
            action(
              tr(
                'Envoyer aux médecins disponibles',
                'إرسال إلى الأطباء المتاحين',
              ),
              () async {
                await transition(id, 'moderate', {
                  'operation': 'broadcast',
                  'specialty': specialty,
                });
              },
              enabled: specialty != null,
            ),
          ] else if (q['specialty_sharing_consent'] == true)
            Text(
              tr(
                'Aucune spécialité avec un médecin disponible.',
                'لا يوجد تخصص فيه طبيب متاح.',
              ),
            )
          else if (specialists.isEmpty)
            MsInfoCard(
              subtitle: tr(
                'Aucun spécialiste vérifié et disponible. Un administrateur doit valider les professionnels.',
                'لا يوجد طبيب مختص متحقق منه ومتاح. على المسؤول اعتماد المهنيين.',
              ),
            )
          else
            DropdownButtonFormField<int>(
              key: ValueKey('specialist-$specialist'),
              initialValue: specialist,
              isExpanded: true,
              itemHeight: null,
              decoration: InputDecoration(
                labelText: tr('Spécialiste disponible', 'طبيب مختص متاح'),
              ),
              items: [
                for (final s in specialists)
                  DropdownMenuItem(
                    value: s['id'] as int,
                    child: Text(
                      '${s['first_name']} ${s['last_name']} · ${s['specialty']}'
                          .trim(),
                    ),
                  ),
              ],
              onChanged: busy ? null : (v) => setState(() => specialist = v),
            ),
          if (q['specialty_sharing_consent'] != true && specialist != null)
            action(
              tr('Affecter / réaffecter', 'تعيين / إعادة تعيين'),
              () async {
                await transition(id, 'moderate', {
                  'operation': 'assign',
                  'specialist_id': specialist,
                });
              },
            ),
        ],
        if (['answered', 'closed'].contains(q['status']) &&
            q['consent'] == true)
          action(
            tr(
              'Préparer une FAQ anonymisée',
              'إعداد سؤال شائع دون بيانات شخصية',
            ),
            () => prepareFaq(q),
          ),
      ],
      if (doctor && q['status'] == 'broadcast')
        action(
          tr('Prendre en charge', 'تولي الطلب'),
          () => claim(q),
          resetEditor: true,
        ),
      if (doctor && contextData != null) ...[
        if (approved != null &&
            approved['revision'] == q['revision'] &&
            ['answered', 'closed'].contains(q['status']))
          MsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Réponse validée', 'إجابة مصادق عليها')),
                SelectableText(approved['text'] as String),
              ],
            ),
          ),
        Text(
          tr('Éléments partagés', 'العناصر المشتركة'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final m in contextData!['dossier_measurements'] as List? ?? [])
          Card(
            child: ListTile(
              title: Text(
                measurementLabel(Map<String, dynamic>.from(m as Map)),
              ),
              subtitle: Text(
                '${date(m['date'])}\n${m['context'] ?? ''}\n${m['symptoms'] ?? m['note'] ?? ''}',
              ),
            ),
          ),
        for (final m in contextData!['measurements'] as List? ?? [])
          Card(
            child: ListTile(
              title: Text(
                (m['values'] as List)
                    .map(
                      (v) =>
                          '${v[isArabic ? 'name_ar' : 'name_fr'] ?? ''} : ${v['value']} ${v['unit']}',
                    )
                    .join(' · '),
              ),
              subtitle: Text(
                '${date(m['measured_at'])}\n${m['symptoms'] ?? ''}',
              ),
            ),
          ),
        for (final doc in contextData!['dossier_documents'] as List? ?? [])
          action(
            '${tr('Télécharger', 'تنزيل')} : ${doc['text']}',
            () => download(
              doc as Map,
              'questions/$id/snapshot-documents/${doc['index']}',
            ),
          ),
        for (final doc in contextData!['documents'] as List? ?? [])
          action(
            '${tr('Télécharger', 'تنزيل')} : ${doc['label']}',
            () => download(doc as Map, 'questions/$id/documents/${doc['id']}'),
          ),
        if (q['status'] != 'closed') ...[
          const SizedBox(height: 20),
          TextField(
            controller: reply,
            minLines: 1,
            maxLines: 5,
            maxLength: 12000,
            enabled: !busy,
            onChanged: (_) => setState(() => dirty = true),
            decoration: InputDecoration(labelText: tr('Votre réponse', 'ردك')),
          ),
          if (dirty && editorRevision != q['revision'])
            TextButton(
              onPressed: () => load(resetEditor: true),
              child: Text(tr('Recharger la réponse', 'إعادة تحميل الرد')),
            ),
          action(
            tr('Envoyer', 'إرسال'),
            () async {
              await api.transition(id, 'send-answer', {
                'text': reply.text.trim(),
                'expected_revision': editorRevision,
              });
            },
            enabled:
                reply.text.trim().isNotEmpty && editorRevision == q['revision'],
            resetEditor: true,
          ),
        ],
      ],
      const SizedBox(height: 20),
      Text(
        tr('Journal des statuts', 'سجل الحالات'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      for (final event in q['events'] as List? ?? [])
        ListTile(
          leading: const Icon(Icons.history_rounded),
          title: Text(status(event['status'])),
          subtitle: Text(
            [
              date(event['created_at']),
              event['detail']?.toString() ?? '',
            ].where((text) => text.isNotEmpty).join('\n'),
          ),
        ),
    ];
  }

  List<Widget> faqProposals() => [
    MsInfoCard(
      subtitle: tr(
        'Relisez le contenu général exact et vérifiez son anonymisation avant publication.',
        'راجع المحتوى العام الدقيق وتحقق من إزالة البيانات الشخصية قبل النشر.',
      ),
    ),
    if (proposals.isEmpty)
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text(
          tr('Aucune proposition à valider.', 'لا توجد اقتراحات للمصادقة.'),
        ),
      ),
    for (final proposal in proposals)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: MsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                proposal['question'] as String,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              SelectableText(proposal['answer'] as String),
              Text(
                '${diseaseName(proposal['disease'])} · ${proposal['language']} · ${tr('Version', 'نسخة')} ${proposal['revision']}',
              ),
              if ((proposal['synonyms'] as List? ?? []).isNotEmpty)
                Text(
                  '${tr('Synonymes à valider', 'مرادفات للمصادقة')} : ${(proposal['synonyms'] as List).join(' · ')}',
                ),
              CheckboxListTile(
                value: attested.contains(proposal['id']),
                title: Text(
                  tr(
                    'Texte exact et anonymisation vérifiés',
                    'تمت مراجعة النص الدقيق وإزالة البيانات الشخصية',
                  ),
                ),
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        if (v == true) {
                          attested.add(proposal['id'] as int);
                        } else {
                          attested.remove(proposal['id']);
                        }
                      }),
              ),
              if (attested.contains(proposal['id']))
                action(
                  tr(
                    'Valider et publier cette FAQ',
                    'المصادقة ونشر هذا السؤال الشائع',
                  ),
                  () async {
                    await api.auth.api(
                      'faq-proposals/${proposal['id']}/publish',
                      body: {
                        'revision': proposal['revision'],
                        'question': proposal['question'],
                        'answer': proposal['answer'],
                        'language': proposal['language'],
                        'anonymized': true,
                        'synonyms': proposal['synonyms'] ?? [],
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final role = AppStore.instance.role;
    final faq = widget.route == '/doctor/faq-validation';
    final moderatorProfile = moderator && widget.route == '/moderator/activity';
    return MsPage(
      route: widget.route,
      title: moderatorProfile
          ? tr('Profil modérateur', 'ملف المشرف')
          : widget.route == '/moderator/request' && widget.questionId == null
          ? tr('Demandes', 'الطلبات')
          : widget.route == '/patient/notifications'
          ? tr('Notifications', 'الإشعارات')
          : faq
          ? tr('Validation FAQ', 'المصادقة على الأسئلة الشائعة')
          : widget.route == '/doctor/profile'
          ? tr('Profil médecin', 'ملف الطبيب')
          : widget.questionId != null
          ? tr('Détail de la demande', 'تفاصيل الطلب')
          : patient
          ? tr('Mes demandes', 'طلباتي')
          : doctor
          ? tr('Demandes attribuées', 'الطلبات المعينة')
          : tr('File de modération', 'قائمة الإشراف'),
      showBack: widget.questionId != null,
      navKind: patient
          ? NavKind.patient
          : doctor
          ? NavKind.doctor
          : NavKind.moderator,
      navIndex: patient
          ? 2
          : faq
          ? 2
          : widget.route == '/doctor/profile' || moderatorProfile
          ? 3
          : widget.route == '/doctor/context'
          ? 1
          : moderator && widget.route != '/moderator/queue'
          ? 1
          : 0,
      children: [
        if (moderatorProfile || widget.route == '/doctor/profile') ...[
          MsInfoCard(
            title: AuthService.instance.user?['email']?.toString(),
            subtitle: [
              '${AuthService.instance.user?['first_name'] ?? ''} ${AuthService.instance.user?['last_name'] ?? ''}'
                  .trim(),
              if (doctor)
                AuthService.instance.user?['specialty']?.toString() ?? '',
              doctor ? tr('Médecin', 'طبيب') : tr('Modérateur', 'مشرف'),
            ].where((value) => value.isNotEmpty).join(' · '),
          ),
          const SizedBox(height: 16),
        ],
        OutlinedButton.icon(
          onPressed: loading || busy ? null : load,
          icon: const Icon(Icons.refresh),
          label: Text(tr('Actualiser', 'تحديث')),
        ),
        const SizedBox(height: 16),
        if (loading) const LinearProgressIndicator(),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: MsInfoCard(
              title: tr('Action non terminée', 'لم تكتمل العملية'),
              subtitle: error,
            ),
          ),
        if (!loading &&
            (error == null ||
                question != null ||
                rows.isNotEmpty ||
                proposals.isNotEmpty)) ...[
          if (moderatorProfile) ...[
            Text(tr('Historique d’activité', 'سجل النشاط')),
            if (rows.isEmpty)
              Text(tr('Aucune activité disponible.', 'لا يوجد نشاط متاح.')),
            for (final row in rows)
              for (final event in (row['events'] as List? ?? []).where(
                (e) => e['is_mine'] == true,
              ))
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text('${row['id']} · ${status(event['status'])}'),
                  subtitle: Text(
                    '${date(event['created_at'])}\n${event['detail'] ?? ''}',
                  ),
                ),
          ] else if (widget.route == '/doctor/profile')
            MsInfoCard(
              subtitle: tr(
                'Compte professionnel contrôlé par le serveur. Seules les demandes attribuées avec consentement actif sont accessibles.',
                'حساب مهني يتحقق منه الخادم. لا تتاح إلا الطلبات المعينة بموافقة سارية.',
              ),
            )
          else if (faq)
            ...faqProposals()
          else if (question != null)
            ...detail(question!)
          else if (widget.route == '/patient/notifications') ...[
            Text(
              '${rows.where((r) => r['is_read'] != true).length} ${tr('non lues', 'غير مقروءة')}',
            ),
            if (rows.any((r) => r['is_read'] != true))
              action(
                tr('Tout marquer comme lu', 'تحديد الكل كمقروء'),
                () async {
                  await api.auth.api(
                    'questions/read-notifications',
                    body: {
                      'ids': rows
                          .where((r) => r['is_read'] != true)
                          .map((r) => r['id'])
                          .toList(),
                    },
                  );
                },
              ),
            Text(
              tr(
                'Les 200 dernières mises à jour de vos demandes.',
                'آخر 200 تحديث لطلباتك.',
              ),
            ),
            if (rows.isEmpty)
              MsEmptyState(
                icon: Icons.notifications_none,
                title: tr('Aucune mise à jour', 'لا توجد تحديثات'),
                subtitle: tr(
                  'Vous retrouverez ici les changements de statut de vos demandes.',
                  'ستجد هنا تغييرات حالة طلباتك.',
                ),
              ),
            for (final row in rows)
              Card(
                child: ListTile(
                  leading: Icon(
                    row['is_read'] == true
                        ? Icons.notifications_none
                        : Icons.mark_email_unread_outlined,
                  ),
                  title: Text(status(row['status'])),
                  subtitle: Text(
                    '${date(row['created_at'])}\n${row['detail'] ?? ''}',
                  ),
                  onTap: busy
                      ? null
                      : () => perform(() async {
                          if (row['is_read'] != true) {
                            await api.auth.api(
                              'questions/read-notifications',
                              body: {
                                'ids': [row['id']],
                              },
                            );
                          }
                          if (!context.mounted) return;
                          await Navigator.of(context).pushNamed(
                            '/patient/validated-answer',
                            arguments: row['question_id'],
                          );
                        }),
                ),
              ),
          ] else
            ...requestList(),
        ],
        if (role == 'doctor' || role == 'moderator')
          TextButton.icon(
            icon: const Icon(Icons.library_books_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ReferenceLibraryScreen(),
              ),
            ),
            label: Text(tr('Bibliothèque de références', 'مكتبة المراجع')),
          ),
        if (role == 'doctor' && !faq)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pushNamed('/doctor/faq-validation'),
            child: Text(
              tr(
                'Valider les propositions FAQ',
                'المصادقة على اقتراحات الأسئلة الشائعة',
              ),
            ),
          ),
      ],
    );
  }
}
