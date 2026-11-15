import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/care_plan.dart';
import '../../core/health_summary.dart';
import '../../core/measurement_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';

class HealthSummaryScreen extends StatefulWidget {
  const HealthSummaryScreen({super.key});
  @override
  State<HealthSummaryScreen> createState() => _HealthSummaryScreenState();
}

class _HealthSummaryScreenState extends State<HealthSummaryScreen> {
  int days = 7;
  String dateLabel(BuildContext context, DateTime date) =>
      MaterialLocalizations.of(context).formatMediumDate(date);

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final summary = HealthSummary(store, days: days);
    final measures = summary.measures;
    final treatments = store
        .list('treatments')
        .where((t) => t['active'] != false)
        .toList();
    final plan = CarePlan(store);
    final pending = summary.pendingReminders;
    final report = [
      tr('MediSuivi — Bilan personnel', 'MediSuivi — ملخص شخصي'),
      '${dateLabel(context, summary.now)} · $days ${tr('jours', 'أيام')}',
      tr(
        'Données déclarées, sans interprétation médicale.',
        'بيانات مُدخلة دون تفسير طبي.',
      ),
      '${tr('Mesures', 'القياسات')} : ${measures.length}',
      '${tr('Jours renseignés', 'الأيام المسجلة')} : ${summary.recordedDays}/$days',
      '${tr('Rappels effectués', 'التذكيرات المنجزة')} : ${summary.events('taken')}',
      '${tr('Rappels ignorés', 'التذكيرات المتجاوزة')} : ${summary.events('skipped')}',
      tr(
        'Traitements actifs recopiés de l’ordonnance',
        'العلاجات النشطة المنقولة من الوصفة',
      ),
      if (treatments.isEmpty) tr('Aucun renseigné', 'لا توجد بيانات'),
      for (final t in treatments) '${plan.title(t)} · ${t['dosage'] ?? ''}',
      tr('Journal des mesures', 'سجل القياسات'),
      for (final m in measures)
        '${DateTime.parse('${m['date']}').toLocal().toIso8601String()} · '
            '${diseaseLabel('${m['disease'] ?? 'Diabète'}')}\n'
            '${measurementLabel(m)}\n${tx(m['context']?.toString())}\n'
            '${m['symptoms'] ?? m['note'] ?? ''}',
    ].join('\n\n');
    return MsPage(
      route: '/patient/summary',
      title: tr('Mon bilan', 'ملخصي'),
      subtitle: tr(
        'Préparer ma prochaine consultation',
        'الاستعداد للاستشارة القادمة',
      ),
      navKind: NavKind.patient,
      children: [
        MsInfoCard(
          subtitle: tr(
            'Bilan local, sans interprétation médicale. Les actions non renseignées ne sont pas comptées comme des oublis.',
            'ملخص محلي دون تفسير طبي. الإجراءات غير المسجلة لا تُحتسب كنسيان.',
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final value in [7, 30, 90])
              ChoiceChip(
                label: Text('$value ${tr('jours', 'أيام')}'),
                selected: days == value,
                onSelected: (_) => setState(() => days = value),
              ),
          ],
        ),
        const SizedBox(height: 12),
        MsInfoCard(
          title: tr('Sur cette période', 'خلال هذه الفترة'),
          subtitle:
              '${measures.length} ${tr('mesures', 'قياسات')} · '
              '${summary.recordedDays}/$days ${tr('jours renseignés', 'أيام مسجلة')}\n'
              '${summary.events('taken')} ${tr('rappels effectués', 'تذكيرات منجزة')} · '
              '${summary.events('skipped')} ${tr('ignorés', 'متجاوزة')}',
        ),
        const SizedBox(height: 16),
        Text(
          tr('À faire aujourd’hui', 'مهام اليوم'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (pending.isEmpty)
          Text(tr('Aucun rappel restant.', 'لا توجد تذكيرات متبقية.')),
        for (final r in pending)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: Text(plan.title(r)),
            subtitle: Text('${r['time']}'),
            onTap: () => Navigator.of(context).pushNamed('/patient/reminders'),
          ),
        TextButton.icon(
          onPressed: () =>
              Navigator.of(context).pushNamed('/patient/add-measure'),
          icon: const Icon(Icons.add),
          label: Text(tx('Nouvelle mesure')),
        ),
        const SizedBox(height: 12),
        Text(
          tr('Aperçu du bilan à copier', 'معاينة الملخص للنسخ'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        MsCard(
          padding: const EdgeInsets.all(22),
          child: SelectableText(
            report,
            style: const TextStyle(
              fontSize: 14,
              height: 1.7,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.copy_outlined),
          label: Text(tr('Copier le bilan', 'نسخ الملخص')),
          onPressed: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(
                  tr('Copier des données de santé ?', 'نسخ بيانات صحية؟'),
                ),
                content: Text(
                  tr(
                    'Ce bilan contient vos mesures, symptômes et traitements. Le presse-papiers peut être accessible à d’autres applications.',
                    'يحتوي الملخص على قياساتك وأعراضك وعلاجاتك. قد تتمكن تطبيقات أخرى من الوصول إلى الحافظة.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(tx('Annuler')),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(tr('Copier', 'نسخ')),
                  ),
                ],
              ),
            );
            if (confirmed != true || !context.mounted) return;
            try {
              await Clipboard.setData(ClipboardData(text: report));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(tr('Bilan copié.', 'تم نسخ الملخص.'))),
              );
            } catch (_) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    tr(
                      'Copie impossible. Sélectionnez le texte du bilan.',
                      'تعذر النسخ. حدد نص الملخص.',
                    ),
                  ),
                ),
              );
            }
          },
        ),
      ],
    );
  }
}
