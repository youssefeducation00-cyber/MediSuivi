import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/care_plan.dart';
import '../../core/device_reminders.dart';
import '../../core/treatment_details.dart';
import '../../core/search_text.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';

Future<void> showTreatmentEditor(
  BuildContext context,
  CarePlan plan, [
  Map<String, dynamic>? row,
]) => showDialog<void>(
  context: context,
  builder: (_) => _CareEditor(reminders: false, row: row, plan: plan),
);

class CarePlanScreen extends StatefulWidget {
  const CarePlanScreen({super.key, required this.reminders});
  final bool reminders;
  @override
  State<CarePlanScreen> createState() => _CarePlanScreenState();
}

class _CarePlanScreenState extends State<CarePlanScreen> {
  final store = AppStore.instance;
  late final plan = CarePlan(store);
  bool ready = false, busy = false;
  String? error;
  final search = TextEditingController();
  String statusFilter = 'all';
  String get collection => widget.reminders ? 'reminders' : 'treatments';
  @override
  void initState() {
    super.initState();
    initialize();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> initialize() async {
    try {
      await plan.initialize();
      if (mounted) {
        setState(() {
          ready = true;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tr(
            'Chargement impossible. Réessayez.',
            'تعذر التحميل. أعد المحاولة.',
          ),
        );
      }
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tr(
            'Opération impossible. Vérifiez les informations et les rappels associés.',
            'تعذرت العملية. تحقق من المعلومات والتذكيرات المرتبطة.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          _CareEditor(reminders: widget.reminders, row: row, plan: plan),
    );
    if (mounted) setState(() {});
  }

  Future<void> scheduleTreatment(Map<String, dynamic> treatment) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CareEditor(
        reminders: true,
        row: null,
        plan: plan,
        initialTreatment: treatment,
      ),
    );
    if (saved == true && mounted) {
      Navigator.of(context).pushNamed('/patient/reminders');
    }
  }

  Future<void> remove(Map<String, dynamic> row) async {
    if (!widget.reminders &&
        store.list('reminders').any((r) => r['treatmentId'] == row['id'])) {
      setState(
        () => error = tr(
          'Détachez les rappels de ce traitement avant de le supprimer.',
          'أزل ارتباط التذكيرات بهذا العلاج قبل حذفه.',
        ),
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Supprimer cet élément ?', 'حذف هذا العنصر؟')),
        content: Text(plan.title(row)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tx('Annuler')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Supprimer', 'حذف')),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      await run(() => plan.remove(collection, row['id'] as String));
    }
  }

  @override
  Widget build(BuildContext context) {
    final allRows = store.list(collection);
    final rows = allRows.where((r) {
      final active = r[widget.reminders ? 'enabled' : 'active'] != false;
      return (statusFilter == 'all' || active == (statusFilter == 'active')) &&
          matchesSearch(
            '${plan.title(r)} ${r['dosage'] ?? ''} ${r['time'] ?? ''}',
            search.text,
          );
    }).toList();
    if (widget.reminders) {
      rows.sort(
        (a, b) => (a['time']?.toString() ?? '99:99').compareTo(
          b['time']?.toString() ?? '99:99',
        ),
      );
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return MsPage(
      route: '/patient/$collection',
      title: widget.reminders
          ? tr('Mes rappels', 'تذكيراتي')
          : tr('Traitements en cours', 'العلاجات الحالية'),
      subtitle: widget.reminders
          ? tr(
              'Horaires et suivi sur cet appareil',
              'المواعيد والمتابعة على هذا الجهاز',
            )
          : tr(
              'Uniquement les traitements déjà prescrits',
              'العلاجات الموصوفة مسبقاً فقط',
            ),
      navKind: NavKind.patient,
      navIndex: widget.reminders ? 1 : 3,
      children: [
        MsInfoCard(
          subtitle: widget.reminders
              ? tr(
                  'Planifiez vos mesures et vos prises de médicaments.',
                  'جدول مواعيد قياساتك وتناول أدويتك.',
                )
              : tr(
                  'Recopiez votre ordonnance. Toute modification de dose se décide avec votre médecin.',
                  'انقل المعلومات من الوصفة. أي تغيير في الجرعة يُقرر مع الطبيب.',
                ),
        ),
        if (widget.reminders)
          ListenableBuilder(
            listenable: DeviceReminders.instance,
            builder: (context, _) {
              final device = DeviceReminders.instance;
              if (!device.supported) {
                return Text(
                  tr(
                    'Les notifications système sont disponibles sur Android et iPhone.',
                    'إشعارات النظام متاحة على أندرويد وآيفون.',
                  ),
                );
              }
              return Column(
                children: [
                  SwitchListTile(
                    title: Text(
                      tr(
                        'Notifications sur cet appareil',
                        'الإشعارات على هذا الجهاز',
                      ),
                    ),
                    value: device.enabled,
                    onChanged: busy
                        ? null
                        : (value) async {
                            setState(() => busy = true);
                            try {
                              if (!await device.setEnabled(value) &&
                                  context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      tr(
                                        'Vérifiez les autorisations de notification sur cet appareil.',
                                        'تحقق من أذونات الإشعارات على هذا الجهاز.',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      tr(
                                        'Impossible de configurer les notifications.',
                                        'تعذر إعداد الإشعارات.',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            } finally {
                              if (mounted) setState(() => busy = false);
                            }
                          },
                  ),
                  if (device.failed)
                    Text(
                      tr(
                        'La programmation des notifications a échoué.',
                        'تعذرت جدولة الإشعارات.',
                      ),
                    ),
                ],
              );
            },
          ),
        const SizedBox(height: 16),
        if (error != null) ...[
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (!ready)
            TextButton(
              onPressed: initialize,
              child: Text(tr('Réessayer', 'إعادة المحاولة')),
            ),
        ],
        if (!ready && error == null)
          const Center(child: CircularProgressIndicator()),
        if (ready) ...[
          ElevatedButton.icon(
            onPressed: busy ? null : () => edit(),
            icon: const Icon(Icons.add),
            label: Text(
              widget.reminders
                  ? tr('Ajouter un rappel', 'إضافة تذكير')
                  : tr('Ajouter un traitement prescrit', 'إضافة علاج موصوف'),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: search,
            decoration: InputDecoration(
              labelText: tr(
                'Rechercher dans cette liste',
                'البحث في هذه القائمة',
              ),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: tr('Effacer la recherche', 'مسح البحث'),
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(search.clear),
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in [
                ('all', tr('Tout', 'الكل')),
                ('active', tr('Actifs', 'نشطة')),
                ('inactive', tr('Inactifs', 'غير نشطة')),
              ])
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: statusFilter == entry.$1,
                  onSelected: (_) => setState(() => statusFilter = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty && allRows.isNotEmpty)
            MsInfoCard(
              subtitle: tr(
                'Aucun résultat pour ces filtres.',
                'لا توجد نتائج لهذه المرشحات.',
              ),
            ),
          if (rows.isEmpty && allRows.isEmpty)
            MsEmptyState(
              icon: widget.reminders
                  ? Icons.schedule_rounded
                  : Icons.medication_outlined,
              title: tr('Aucun élément enregistré.', 'لم يتم تسجيل أي عنصر.'),
              subtitle: widget.reminders
                  ? tr(
                      'Ajoutez votre premier rappel pour organiser votre quotidien.',
                      'أضف تذكيرك الأول لتنظيم يومك.',
                    )
                  : tr(
                      'Ajoutez un traitement depuis votre ordonnance pour le retrouver ici.',
                      'أضف علاجا من وصفتك لتجده هنا.',
                    ),
            ),
          for (final row in rows) ...[
            MsCard(
              border: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          plan.title(row),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Modifier', 'تعديل'),
                        onPressed: busy ? null : () => edit(row),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: tr('Supprimer', 'حذف'),
                        onPressed: busy ? null : () => remove(row),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                  if (widget.reminders) ...[
                    Text(
                      plan.configured(row)
                          ? '${row['time']} · ${recurrenceLabel(row['recurrence']?.toString() ?? '')}'
                          : tr(
                              'Ancien rappel : ajoutez un horaire en le modifiant.',
                              'تذكير قديم: أضف موعداً عبر التعديل.',
                            ),
                    ),
                    Text(
                      row['enabled'] == false
                          ? tr('Désactivé', 'معطل')
                          : tr('Activé', 'مفعل'),
                    ),
                    Text(
                      row['treatmentId'] != null
                          ? tr('Prise de médicament', 'تناول الدواء')
                          : tr('Mesure de santé', 'قياس صحي'),
                    ),
                    if (row['completedDate'] == today)
                      MsPill(
                        label: tr('Enregistré aujourd’hui', 'تم التسجيل اليوم'),
                      ),
                    if (row['enabled'] != false &&
                        plan.configured(row) &&
                        row['completedDate'] != today &&
                        !(row['recurrence'] == 'weekdays' &&
                            DateTime.now().weekday > 5))
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: busy
                                ? null
                                : () => run(
                                    () => plan.record(
                                      row['id'] as String,
                                      'taken',
                                    ),
                                  ),
                            icon: const Icon(Icons.check),
                            label: Text(
                              tr('Marquer effectué', 'تسجيل الإنجاز'),
                            ),
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => run(
                                    () => plan.record(
                                      row['id'] as String,
                                      'skipped',
                                    ),
                                  ),
                            child: Text(
                              tr('Ignorer aujourd’hui', 'تجاوز اليوم'),
                            ),
                          ),
                        ],
                      ),
                    if ((row['history'] as List? ?? []).isNotEmpty)
                      ExpansionTile(
                        title: Text(tr('Historique', 'السجل')),
                        children: [
                          for (final event in (row['history'] as List).reversed)
                            ListTile(
                              title: Text(
                                event['status'] == 'taken'
                                    ? tr('Effectué', 'تم الإنجاز')
                                    : tr('Ignoré', 'تم التجاوز'),
                              ),
                              subtitle: Text(event['at'].toString()),
                            ),
                        ],
                      ),
                  ] else ...[
                    if (row['dosage'] != null) Text(row['dosage'] as String),
                    if ((row['details'] as Map? ?? {}).values.any(
                      (v) => v.toString().isNotEmpty,
                    ))
                      ExpansionTile(
                        title: Text(
                          tr('Détails du traitement', 'تفاصيل العلاج'),
                        ),
                        children: [
                          for (final key in treatmentDetailLabels.keys)
                            if ((row['details'] as Map?)?[key]
                                    ?.toString()
                                    .isNotEmpty ??
                                false)
                              ListTile(
                                title: Text(treatmentDetailLabel(key)),
                                subtitle: Text(row['details'][key].toString()),
                              ),
                        ],
                      ),
                    MsPill(
                      label: row['active'] == false
                          ? tr('Inactif', 'غير نشط')
                          : tr('Actif', 'نشط'),
                    ),
                    if (row['active'] != false)
                      TextButton.icon(
                        onPressed: busy ? null : () => scheduleTreatment(row),
                        icon: const Icon(Icons.alarm_add_outlined),
                        label: Text(tr('Planifier une prise', 'جدولة جرعة')),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

String recurrenceLabel(String value) => switch (value) {
  'daily' => tr('Tous les jours', 'كل يوم'),
  'weekdays' => tr('Du lundi au vendredi', 'من الاثنين إلى الجمعة'),
  'once' => tr('Une fois', 'مرة واحدة'),
  _ => tr('À configurer', 'يجب ضبطه'),
};

class _CareEditor extends StatefulWidget {
  const _CareEditor({
    required this.reminders,
    required this.row,
    required this.plan,
    this.initialTreatment,
  });
  final bool reminders;
  final Map<String, dynamic>? row;
  final CarePlan plan;
  final Map<String, dynamic>? initialTreatment;
  @override
  State<_CareEditor> createState() => _CareEditorState();
}

class _CareEditorState extends State<_CareEditor> {
  final form = GlobalKey<FormState>();
  late final details = <String, TextEditingController>{
    for (final key in treatmentDetailLabels.keys)
      key: TextEditingController(
        text: (widget.row?['details'] as Map?)?[key]?.toString() ?? '',
      ),
  };
  late final title = TextEditingController(
    text: widget.plan.title(widget.row ?? widget.initialTreatment ?? {}),
  );
  late final dosage = TextEditingController(
    text: widget.row?['dosage']?.toString() ?? '',
  );
  late final time = TextEditingController(
    text: widget.row?['time']?.toString() ?? '',
  );
  late String recurrence =
      ['daily', 'weekdays', 'once'].contains(widget.row?['recurrence'])
      ? widget.row!['recurrence'] as String
      : 'daily';
  late bool enabled =
      widget.row?[widget.reminders ? 'enabled' : 'active'] != false;
  late String? treatment =
      (widget.row?['treatmentId'] ?? widget.initialTreatment?['id']) as String?;
  bool saving = false;
  String? error;
  @override
  void dispose() {
    title.dispose();
    dosage.dispose();
    time.dispose();
    for (final controller in details.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (widget.reminders) {
        await widget.plan.saveReminder(
          id: widget.row?['id'] as String?,
          title: title.text,
          time: time.text,
          recurrence: recurrence,
          treatmentId: treatment,
          enabled: enabled,
        );
      } else {
        await widget.plan.saveTreatment(
          id: widget.row?['id'] as String?,
          name: title.text,
          dosage: dosage.text,
          active: enabled,
          details: {for (final e in details.entries) e.key: e.value.text},
        );
      }
      if (mounted) {
        Navigator.pop(context, widget.initialTreatment == null ? null : true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = tr(
            'Vérifiez les champs et le traitement associé.',
            'تحقق من الحقول والعلاج المرتبط.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final treatments = widget.plan.store
        .list('treatments')
        .where((t) => t['active'] != false || t['id'] == treatment)
        .toList();
    if (treatment != null && !treatments.any((t) => t['id'] == treatment)) {
      treatment = null;
    }
    return AlertDialog(
      title: Text(
        widget.reminders
            ? tr('Configurer le rappel', 'ضبط التذكير')
            : tr('Traitement prescrit', 'علاج موصوف'),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: title,
                  enabled: !saving,
                  maxLength: 200,
                  decoration: InputDecoration(
                    labelText: tr('Libellé', 'الاسم'),
                  ),
                  validator: (v) => (v?.trim().isEmpty ?? true)
                      ? tr('Champ requis', 'حقل مطلوب')
                      : null,
                ),
                const SizedBox(height: 12),
                if (!widget.reminders)
                  TextFormField(
                    controller: dosage,
                    enabled: !saving,
                    maxLength: 1000,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: tr('Posologie prescrite', 'الجرعة الموصوفة'),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true)
                        ? tr('Champ requis', 'حقل مطلوب')
                        : null,
                  ),
                if (!widget.reminders) ...[
                  const SizedBox(height: 12),
                  Text(
                    tr(
                      'Recopiez les détails de votre ordonnance. Les informations ci-dessous sont facultatives.',
                      'انقل تفاصيل وصفتك الطبية. المعلومات أدناه اختيارية.',
                    ),
                  ),
                  for (final key in treatmentDetailLabels.keys)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextFormField(
                        key: ValueKey('treatment:$key'),
                        controller: details[key],
                        enabled: !saving,
                        maxLength: 2000,
                        minLines:
                            [
                              'instructions',
                              'sideEffects',
                              'notes',
                            ].contains(key)
                            ? 2
                            : 1,
                        maxLines:
                            [
                              'instructions',
                              'sideEffects',
                              'notes',
                            ].contains(key)
                            ? 4
                            : 1,
                        decoration: InputDecoration(
                          labelText: treatmentDetailLabel(key),
                          hintText: key.endsWith('Date') ? 'JJ/MM/AAAA' : null,
                          suffixIcon: key.endsWith('Date')
                              ? IconButton(
                                  tooltip: tr(
                                    'Choisir une date',
                                    'اختيار التاريخ',
                                  ),
                                  icon: const Icon(
                                    Icons.calendar_month_outlined,
                                  ),
                                  onPressed: saving
                                      ? null
                                      : () async {
                                          final date = await showDatePicker(
                                            context: context,
                                            initialDate:
                                                treatmentDate(
                                                  details[key]!.text,
                                                ) ??
                                                DateTime.now(),
                                            firstDate: DateTime(1900),
                                            lastDate: DateTime(9999, 12, 31),
                                          );
                                          if (date != null && mounted) {
                                            details[key]!.text =
                                                '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
                                          }
                                        },
                                )
                              : null,
                        ),
                        validator: (value) {
                          if (!key.endsWith('Date') || value!.trim().isEmpty) {
                            return null;
                          }
                          final parsed = treatmentDate(value.trim());
                          if (parsed == null) {
                            return tr(
                              'Date invalide (JJ/MM/AAAA).',
                              'تاريخ غير صحيح (يوم/شهر/سنة).',
                            );
                          }
                          final start = treatmentDate(
                            details['startDate']!.text.trim(),
                          );
                          if (key == 'endDate' &&
                              start != null &&
                              parsed.isBefore(start)) {
                            return tr(
                              'La fin doit suivre le début.',
                              'يجب أن تكون النهاية بعد البداية.',
                            );
                          }
                          return null;
                        },
                      ),
                    ),
                ],
                if (widget.reminders) ...[
                  TextFormField(
                    controller: time,
                    readOnly: true,
                    enabled: !saving,
                    decoration: InputDecoration(
                      labelText: tr('Heure', 'الوقت'),
                      suffixIcon: const Icon(Icons.schedule),
                    ),
                    validator: (v) =>
                        RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(v ?? '')
                        ? null
                        : tr('Choisissez une heure', 'اختر وقتاً'),
                    onTap: () async {
                      final parts = time.text.split(':');
                      final hour = parts.length == 2
                          ? int.tryParse(parts[0])
                          : null;
                      final minute = parts.length == 2
                          ? int.tryParse(parts[1])
                          : null;
                      final result = await showTimePicker(
                        context: context,
                        initialTime:
                            hour != null &&
                                hour >= 0 &&
                                hour < 24 &&
                                minute != null &&
                                minute >= 0 &&
                                minute < 60
                            ? TimeOfDay(hour: hour, minute: minute)
                            : TimeOfDay.now(),
                      );
                      if (result != null && mounted) {
                        time.text =
                            '${result.hour.toString().padLeft(2, '0')}:${result.minute.toString().padLeft(2, '0')}';
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    itemHeight: null,
                    initialValue: recurrence,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: tr('Récurrence', 'التكرار'),
                    ),
                    items: [
                      for (final value in ['daily', 'weekdays', 'once'])
                        DropdownMenuItem(
                          value: value,
                          child: Text(recurrenceLabel(value)),
                        ),
                    ],
                    onChanged: saving
                        ? null
                        : (v) => setState(() => recurrence = v!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    itemHeight: null,
                    initialValue: treatment,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: tr(
                        'Action à rappeler',
                        'الإجراء المراد التذكير به',
                      ),
                    ),
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text(tr('Faire une mesure', 'إجراء قياس')),
                      ),
                      for (final t in treatments)
                        DropdownMenuItem(
                          value: t['id'] as String,
                          child: Text(
                            widget.plan.title(t),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: saving
                        ? null
                        : (v) => setState(() => treatment = v),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Actif', 'نشط')),
                  value: enabled,
                  onChanged: saving ? null : (v) => setState(() => enabled = v),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: Text(tx('Annuler')),
        ),
        TextButton(
          onPressed: saving ? null : save,
          child: Text(tx('Enregistrer')),
        ),
      ],
    );
  }
}
