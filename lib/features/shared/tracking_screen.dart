import '../../core/widgets/ms_page.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/theme/app_colors.dart';
import '../specs/screen_spec.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_store.dart';
import '../../core/app_language.dart';
import '../../core/measurement_format.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({
    super.key,
    this.initialDisease = 'Diabète',
    this.route = '/patient/tracking',
  });
  final String initialDisease;
  final String route;
  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final store = AppStore.instance;
  late String disease = widget.initialDisease;
  final controllers = <String, TextEditingController>{};
  final symptoms = TextEditingController();
  final date = TextEditingController(
    text: DateTime.now().toIso8601String().substring(0, 16),
  );
  String unit = 'g/L';
  final dateLabel = TextEditingController();
  String? historyContext;
  String contextLabel = 'À jeun';
  int days = 7;
  bool peakPrescribed = false;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    store.addListener(refresh);
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  Map<String, String> get metrics => disease == 'Diabète'
      ? {'Glycémie': unit}
      : disease == 'Hypertension'
      ? {
          'Systolique': 'mmHg',
          'Diastolique': 'mmHg',
          'Fréquence cardiaque': 'bpm',
        }
      : {
          'Crises': 'nombre',
          'Prises du traitement': 'nombre',
          if (peakPrescribed) 'Débit expiratoire de pointe': 'L/min',
        };
  @override
  void dispose() {
    store.removeListener(refresh);
    for (final c in controllers.values) {
      c.dispose();
    }
    symptoms.dispose();
    date.dispose();
    dateLabel.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      if (store.role != 'patient') throw StateError('Accès refusé');
      if (!store.patientDiseases.contains(disease)) {
        throw StateError('Maladie non sélectionnée');
      }
      final when = DateTime.tryParse(date.text.trim());
      if (when == null ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$')
              .hasMatch(date.text.trim()) ||
          when.toIso8601String().substring(0, 16) != date.text.trim() ||
          when.isAfter(DateTime.now())) {
        throw StateError('Date passée requise : AAAA-MM-JJTHH:MM');
      }
      final values = <String, dynamic>{};
      for (final e in metrics.entries) {
        final number = double.tryParse(
          controllers[e.key]!.text.trim().replaceAll(',', '.'),
        );
        final count = e.value == 'nombre';
        if (number == null ||
            !number.isFinite ||
            (count
                ? number < 0 || number != number.roundToDouble()
                : number <= 0)) {
          throw StateError(
            'Valeur numérique ${count ? 'entière positive ou nulle' : 'positive'} requise : ${e.key}',
          );
        }
        values[e.key] = {'value': number, 'unit': e.value};
      }
      await store.add('measures', {
        'disease': disease,
        'date': when.toIso8601String(),
        'values': values,
        'context': contextLabel,
        'symptoms': symptoms.text.trim(),
        'peakPrescribed': peakPrescribed,
        if (disease == 'Diabète') 'value': values['Glycémie']['value'],
        if (disease == 'Diabète') 'unit': unit,
      });
      if (mounted) {
        for (final c in controllers.values) {
          c.clear();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Mesure enregistrée.', 'تم حفظ القياس.')),
            action: SnackBarAction(
              label: tr('Planifier un rappel', 'جدولة تذكير'),
              onPressed: () {
                Navigator.of(context).pushNamed('/patient/reminders');
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = uiError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String displayDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final local = MaterialLocalizations.of(context);
    return '${local.formatMediumDate(parsed)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(parsed), alwaysUse24HourFormat: true)}';
  }

  Future<void> chooseDateTime() async {
    final now = DateTime.now();
    final earliest = DateTime(1900);
    final existing = DateTime.tryParse(date.text) ?? now;
    final initial = existing.isAfter(now)
        ? now
        : existing.isBefore(earliest)
        ? earliest
        : existing;
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: earliest,
      lastDate: now,
    );
    if (!mounted || day == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted || time == null) return;
    final selected = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    if (selected.isAfter(DateTime.now())) {
      setState(
        () => error = tr(
          'Choisissez une date et une heure passées.',
          'اختر تاريخاً ووقتاً سابقين.',
        ),
      );
      return;
    }
    setState(() {
      date.text = selected.toIso8601String().substring(0, 16);
      error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final diseases = store.patientDiseases;
    if (diseases.isEmpty) {
      return MsPage(
        route: widget.route,
        title: tr('Mes suivis', 'متابعاتي'),
        navKind: NavKind.patient,
        navIndex: 1,
        subtitle: tr('Un espace dédié à vos maladies.', 'مساحة مخصصة لأمراضك.'),
        children: [
          MsInfoCard(
            title: tr('Aucune maladie sélectionnée', 'لم يتم اختيار مرض'),
            subtitle: tr(
              'Ajoutez une maladie pour enregistrer vos mesures et consulter votre historique.',
              'أضف مرضاً لتسجيل قياساتك وعرض سجلك.',
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () =>
                Navigator.of(context).pushNamed('/patient/diseases'),
            icon: const Icon(Icons.add),
            label: Text(tr('Ajouter une maladie', 'إضافة مرض')),
          ),
        ],
      );
    }
    if (!diseases.contains(disease)) disease = diseases.first;
    final formattedDate = displayDate(date.text);
    if (dateLabel.text != formattedDate) dateLabel.text = formattedDate;
    final metricMap = metrics;
    for (final key in metricMap.keys) {
      controllers.putIfAbsent(key, () => TextEditingController());
    }
    final stored = store
        .list('measures')
        .where((m) => (m['disease'] ?? 'Diabète') == disease)
        .toList();
    final allMeasures =
        stored
            .where(
              (m) =>
                  m['date'] is String &&
                  DateTime.tryParse(m['date'] as String) != null,
            )
            .toList()
          ..sort(
            (a, b) =>
                DateTime.parse(b['date'] as String)
                    .compareTo(DateTime.parse(a['date'] as String)),
          );
    final measures = allMeasures
        .where(
          (m) =>
              DateTime.parse(m['date'] as String)
                  .isAfter(DateTime.now().subtract(Duration(days: days))) &&
              (disease != 'Diabète' ||
                  historyContext == null ||
                  m['context'] == historyContext),
        )
        .toList();
    final formOnly = widget.route == '/patient/add-measure';
    final historyOnly = widget.route == '/patient/history';
    final combined = widget.route == '/patient/tracking';
    final overview = !formOnly && !historyOnly && !combined;
    return MsPage(
      route: widget.route,
      title: formOnly
          ? tx('Nouvelle mesure')
          : historyOnly
          ? tx('Historique')
          : combined
          ? tr('Mes suivis', 'متابعاتي')
          : diseaseLabel(disease),
      subtitle: formOnly || historyOnly
          ? diseaseLabel(disease)
          : tx('Mesures et tendance'),
      navKind: NavKind.patient,
      navIndex: 1,
      children: [
        if (stored.length != allMeasures.length) ...[
          MsInfoCard(
            subtitle: tr(
              'Certaines anciennes mesures ont une date illisible. Elles sont conservées mais exclues des courbes.',
              'بعض القياسات القديمة لها تاريخ غير مقروء. يتم الاحتفاظ بها دون عرضها في المنحنيات.',
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (overview) ...[
          MsCard(
            radius: 22,
            border: true,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OverflowBar(
                  alignment: MainAxisAlignment.spaceBetween,
                  spacing: 8,
                  overflowSpacing: 8,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: [
                    MsPill(label: tx('Dernière mesure'), filled: true),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.add),
                      tooltip: tx('Nouvelle mesure'),
                      onPressed: () => Navigator.of(
                        context,
                      ).pushNamed('/patient/add-measure', arguments: disease),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  allMeasures.isEmpty
                      ? '—'
                      : measurementLabel(allMeasures.first),
                  style: const TextStyle(
                    fontSize: 31,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  allMeasures.isEmpty
                      ? tr(
                          'Aucune mesure enregistrée.',
                          'لا توجد قياسات محفوظة.',
                        )
                      : '${displayDate(allMeasures.first['date'] as String)} · ${tx(allMeasures.first['context'] as String?)}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final metric in metricMap.keys)
            chart(measures, metric, metricMap[metric]!),
          const SizedBox(height: 24),
          Row(
            children: [
              for (final entry in [
                ('Mesure', Icons.add, '/patient/add-measure'),
                ('Historique', Icons.north_east, '/patient/history'),
                ('Rappels', Icons.schedule, '/patient/reminders'),
              ]) ...[
                Expanded(
                  child: InkWell(
                    onTap: () =>
                        Navigator.of(context)
                            .pushNamed(entry.$3, arguments: disease),
                    child: MsCard(
                      child: Column(
                        children: [
                          Icon(entry.$2, size: 20),
                          const SizedBox(height: 4),
                          Text(
                            entry.$1 == 'Mesure'
                                ? tr('Mesure', 'قياس')
                                : entry.$1 == 'Rappels'
                                ? tr('Rappels', 'تذكيرات')
                                : tx(entry.$1),
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (entry.$3 != '/patient/reminders') const SizedBox(width: 8),
              ],
            ],
          ),
        ],
        if (overview && disease == 'Diabète')
          OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(context).pushNamed('/patient/add-document'),
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(tr('Ajouter un bilan médical', 'إضافة تقرير طبي')),
          ),
        if (formOnly || combined) ...[
          DropdownButtonFormField<String>(
            isExpanded: true,
            itemHeight: null,
            initialValue: disease,
            items: [
              for (final d in diseases)
                DropdownMenuItem(value: d, child: Text(diseaseLabel(d))),
            ],
            onChanged: saving ? null : (v) => setState(() => disease = v!),
          ),
          if (disease == 'Diabète') ...[
            DropdownButton<String>(
              isExpanded: true,
              value: unit,
              items: [
                for (final u in ['g/L', 'mg/dL', 'mmol/L'])
                  DropdownMenuItem(value: u, child: Text(u)),
              ],
              onChanged: (v) => setState(() => unit = v!),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in ['À jeun', 'Avant repas', 'Après repas'])
                  ChoiceChip(
                    label: Text(tx(c)),
                    selected: contextLabel == c,
                    onSelected: saving
                        ? null
                        : (_) => setState(() => contextLabel = c),
                  ),
              ],
            ),
          ],
          if (disease == 'Asthme')
            CheckboxListTile(
              value: peakPrescribed,
              onChanged: (v) => setState(() => peakPrescribed = v!),
              title: Text(
                tr(
                  'Débit expiratoire de pointe prescrit par mon médecin',
                  'قياس ذروة تدفق الزفير موصوف من طرف الطبيب',
                ),
              ),
            ),
          for (final e in metricMap.entries)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                controller: controllers[e.key],
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: '${metricLabel(e.key)} (${e.value})',
                ),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: dateLabel,
            readOnly: true,
            enabled: !saving,
            onTap: saving ? null : chooseDateTime,
            decoration: InputDecoration(
              labelText: tr('Date et heure', 'التاريخ والوقت'),
              suffixIcon: const Icon(Icons.calendar_month_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: symptoms,
            decoration: InputDecoration(
              labelText: tr('Symptômes / note', 'الأعراض / ملاحظة'),
            ),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: saving ? null : save,
            child: Text(tr('Enregistrer', 'حفظ')),
          ),
        ],
        if (historyOnly || combined) ...[
          const SizedBox(height: 20),
          Text(
            tr('Historique et courbes', 'السجل والمنحنيات'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (historyOnly) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: disease,
              isExpanded: true,
              itemHeight: null,
              decoration: InputDecoration(labelText: tr('Pathologie', 'المرض')),
              items: [
                for (final d in diseases)
                  DropdownMenuItem(value: d, child: Text(diseaseLabel(d))),
              ],
              onChanged: (v) => setState(() => disease = v!),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            children: [
              for (final period in [7, 30, 90])
                ChoiceChip(
                  label: Text('$period ${tr('jours', 'يوما')}'),
                  selected: days == period,
                  onSelected: (_) => setState(() => days = period),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (disease == 'Diabète') ...[
            DropdownButtonFormField<String>(
              initialValue: historyContext ?? 'all',
              isExpanded: true,
              itemHeight: null,
              decoration: InputDecoration(
                labelText: tr('Contexte des mesures', 'سياق القياسات'),
              ),
              items: [
                DropdownMenuItem(
                  value: 'all',
                  child: Text(tr('Tous les contextes', 'كل السياقات')),
                ),
                for (final c in ['À jeun', 'Avant repas', 'Après repas'])
                  DropdownMenuItem(value: c, child: Text(tx(c))),
              ],
              onChanged: (v) =>
                  setState(() => historyContext = v == 'all' ? null : v),
            ),
            const SizedBox(height: 14),
          ],
          if (measures.isEmpty)
            MsInfoCard(
              subtitle: historyContext != null && disease == 'Diabète'
                  ? tr(
                      'Aucune mesure ne correspond aux filtres.',
                      'لا توجد قياسات تطابق المرشحات.',
                    )
                  : tr(
                      'Aucune mesure dans cette période.',
                      'لا توجد قياسات في هذه الفترة.',
                    ),
            ),
          for (final metric in metricMap.keys)
            chart(measures, metric, metricMap[metric]!),
          const SizedBox(height: 14),
          Text(
            tx('Mesures récentes'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final m in measures)
            Card(
              child: ListTile(
                title: Text(measurementLabel(m)),
                subtitle: Text(
                  '${displayDate(m['date'] as String)}\n${tx(m['context'] as String?)}\n${m['symptoms'] ?? m['note'] ?? ''}',
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget chart(
    List<Map<String, dynamic>> measures,
    String metric,
    String unit,
  ) {
    final samples = <Map<String, dynamic>>[];
    for (final m in measures.reversed) {
      num? v;
      String? sourceUnit;
      if (m['values'] is Map && (m['values'] as Map)[metric] is Map) {
        final candidate = (m['values'] as Map)[metric]['value'];
        if (candidate is num && candidate.isFinite) v = candidate;
        sourceUnit = (m['values'] as Map)[metric]['unit']?.toString();
      } else if (metric == 'Glycémie') {
        final candidate = m['value'];
        if (candidate is num && candidate.isFinite) v = candidate;
        sourceUnit = m['unit']?.toString() ?? 'g/L';
      }
      // Never compare different units without an approved conversion rule.
      if (v != null && sourceUnit == unit) {
        samples.add({'v': v, 'date': m['date']});
      }
    }
    if (samples.isEmpty) return const SizedBox.shrink();
    final plotted = samples.length > 14
        ? samples.sublist(samples.length - 14)
        : samples;
    final maxValue = math.max(
      1.0,
      plotted.map((e) => (e['v'] as num).toDouble()).reduce(math.max),
    );
    final labelScale = MediaQuery.textScalerOf(context).scale(12);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${metricLabel(metric)} · $unit',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 5),
            Text(
              tr('14 dernières mesures au maximum', 'آخر 14 قياسا كحد أقصى'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            Directionality(
              textDirection: TextDirection.ltr,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final s in plotted)
                      SizedBox(
                        width: math.max(58, labelScale * 5),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${s['v']}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: 28,
                              height: 90 * (s['v'] as num) / maxValue,
                              decoration: BoxDecoration(
                                color: s == plotted.last
                                    ? AppColors.accent
                                    : AppColors.mint,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(8),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              measurementDay(s['date'] as String),
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
