import 'package:flutter/material.dart';

import '../../core/app_language.dart';
import '../../core/app_store.dart';
import '../../core/auth_service.dart';
import '../../core/care_plan.dart';
import '../../core/measurement_format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/health_motif.dart';
import '../../core/widgets/ms_components.dart';
import '../../core/widgets/ms_page.dart';
import '../specs/screen_spec.dart';

class PatientDashboard extends StatelessWidget {
  const PatientDashboard({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppStore.instance,
    builder: (context, _) => dashboard(context),
  );

  Widget dashboard(BuildContext context) {
    final store = AppStore.instance;
    final diseases = store.patientDiseases;
    final plan = CarePlan(store);
    final now = DateTime.now();
    final today = now.toIso8601String().substring(0, 10);
    final name =
        (store.data['patientName'] ??
                AuthService.instance.user?['first_name'] ??
                '')
            .toString()
            .trim();
    final pending =
        store
            .list('reminders')
            .where(
              (r) =>
                  plan.configured(r) &&
                  r['enabled'] != false &&
                  r['completedDate'] != today &&
                  !(r['recurrence'] == 'weekdays' && now.weekday > 5),
            )
            .toList()
          ..sort(
            (a, b) => (a['time'] as String).compareTo(b['time'] as String),
          );
    final measures =
        store
            .list('measures')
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
    void go(String route, [Object? argument]) =>
        Navigator.of(context).pushNamed(route, arguments: argument);
    final followups = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          title: tr('Mes suivis', 'متابعاتي'),
          action: tr('Ajouter une maladie', 'إضافة مرض'),
          onTap: () => go('/patient/diseases'),
        ),
        if (diseases.isEmpty)
          MsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.favorite_border_rounded,
                  size: 32,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 18),
                Text(
                  tr(
                    'Votre espace est prêt à être personnalisé',
                    'مساحتك جاهزة للتخصيص',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'Aucune maladie ajoutée. Seuls les suivis que vous choisissez apparaîtront ici.',
                    'لم تتم إضافة مرض. ستظهر هنا فقط المتابعات التي تختارها.',
                  ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () => go('/patient/diseases'),
                  icon: const Icon(Icons.add),
                  label: Text(tr('Personnaliser mon espace', 'تخصيص مساحتي')),
                ),
              ],
            ),
          )
        else ...[
          for (final disease in diseases)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _FollowupCard(
                disease: disease,
                latest: measures
                    .where((m) => (m['disease'] ?? 'Diabète') == disease)
                    .firstOrNull,
                onOpen: () => go('/patient/tracking', disease),
                onMeasure: () => go('/patient/add-measure', disease),
                onHistory: () => go('/patient/history', disease),
              ),
            ),
          TextButton.icon(
            onPressed: () => go('/tracking-settings', 'manage'),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: Text(tr('Personnaliser mes suivis', 'تخصيص متابعاتي')),
          ),
        ],
      ],
    );
    final healthSpace = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(
          title: tr('Mon espace santé', 'مساحتي الصحية'),
          action: tr('Mon profil', 'ملفي الشخصي'),
          onTap: () => go('/patient/profile'),
        ),
        _Shortcuts(onGo: go),
        const SizedBox(height: 18),
        MsCard(
          color: AppColors.accentSoft,
          border: false,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.summarize_outlined,
                color: AppColors.accent,
                size: 26,
              ),
              const SizedBox(height: 14),
              Text(
                tr(
                  'Prêt pour votre prochain rendez-vous ?',
                  'هل أنت مستعد لموعدك القادم؟',
                ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'Retrouvez vos mesures et votre suivi dans un bilan facile à consulter.',
                  'اعثر على قياساتك ومتابعتك في ملخص سهل الاطلاع.',
                ),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => go('/patient/summary'),
                icon: const Icon(Icons.summarize_outlined, size: 18),
                label: Text(
                  tr(
                    'Mon bilan et mes rappels du jour',
                    'ملخصي وتذكيراتي اليوم',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return MsPage(
      route: '/patient/home',
      title: '${tr('Bonjour', 'مرحباً')}${name.isEmpty ? '' : ', $name'}',
      subtitle: MaterialLocalizations.of(context).formatFullDate(now),
      navKind: NavKind.patient,
      showBack: false,
      children: [
        _TodayCard(
          pending: pending,
          diseases: diseases,
          plan: plan,
          onTap: () => go(
            pending.isNotEmpty
                ? '/patient/reminders'
                : diseases.isEmpty
                ? '/patient/diseases'
                : '/patient/add-measure',
            diseases.firstOrNull,
          ),
        ),
        const SizedBox(height: 18),
        _Overview(
          diseases: diseases.length,
          measures: measures.length,
          reminders: pending.length,
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(
            tr('Mesures, médicaments et rappels', 'القياسات والأدوية والتذكيرات'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        MsCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.monitor_heart_outlined),
                title: Text(tr('Saisir une mesure', 'إدخال قياس')),
                onTap: () => go('/patient/add-measure', diseases.firstOrNull),
              ),
              ListTile(
                leading: const Icon(Icons.medication_outlined),
                title: Text(tr('Mes médicaments', 'أدويتي')),
                onTap: () => go('/patient/treatments'),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: Text(tr('Rappels et notifications', 'التذكيرات والإشعارات')),
                onTap: () => go('/patient/reminders'),
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 800 ||
                MediaQuery.textScalerOf(context).scale(14) > 21) {
              return Column(children: [followups, healthSpace]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: followups),
                const SizedBox(width: 28),
                Expanded(flex: 5, child: healthSpace),
              ],
            );
          },
        ),
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AuthService.demoMode
                    ? tr(
                        'Vos données restent sur cet appareil en mode démonstration.',
                        'تبقى بياناتك على هذا الجهاز في الوضع التجريبي.',
                      )
                    : tr(
                        'Vos données sont enregistrées dans votre compte. Vous choisissez ce que vous partagez.',
                        'بياناتك محفوظة في حسابك. أنت تختار ما تشاركه.',
                      ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.pending,
    required this.diseases,
    required this.plan,
    required this.onTap,
  });
  final List<Map<String, dynamic>> pending;
  final List<String> diseases;
  final CarePlan plan;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF153A49), Color(0xFF235B60)],
      ),
      borderRadius: BorderRadius.circular(28),
      boxShadow: const [
        BoxShadow(
          color: Color(0x18153A49),
          blurRadius: 28,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: Stack(
      children: [
        const PositionedDirectional(
          top: -65,
          end: -55,
          width: 270,
          height: 270,
          child: HealthMotif(),
        ),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.wb_sunny_outlined,
                      color: AppColors.mint,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tx('Aujourd’hui'),
                      style: const TextStyle(
                        color: AppColors.mint,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                pending.isEmpty
                    ? tr(
                        'Un peu d’attention.\nChaque jour.',
                        'قليل من الاهتمام.\nكل يوم.',
                      )
                    : tr(
                        'Rappels à suivre : ${pending.length}',
                        'تذكيرات للمتابعة: ${pending.length}',
                      ),
                style: const TextStyle(
                  fontSize: 29,
                  height: 1.2,
                  letterSpacing: -.8,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                pending.isEmpty
                    ? diseases.isEmpty
                          ? tr(
                              'Commencez par choisir les suivis qui vous concernent.',
                              'ابدأ باختيار المتابعات التي تخصك.',
                            )
                          : tr(
                              'Vos mesures, vos habitudes, votre rythme.',
                              'قياساتك، عاداتك، إيقاعك.',
                            )
                    : '${plan.title(pending.first)} · ${pending.first['time']}',
                style: const TextStyle(
                  color: Color(0xFFDBEAE7),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.mint,
                    foregroundColor: AppColors.primaryDark,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: onTap,
                  icon: Icon(
                    pending.isEmpty
                        ? Icons.add_rounded
                        : Icons.schedule_rounded,
                    size: 20,
                  ),
                  label: Text(
                    pending.isEmpty
                        ? diseases.isEmpty
                              ? tr('Choisir mes maladies', 'اختيار أمراضي')
                              : tr('Ajouter une mesure', 'إضافة قياس')
                        : tr('Voir mes rappels', 'عرض تذكيراتي'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.diseases,
    required this.measures,
    required this.reminders,
  });
  final int diseases, measures, reminders;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 600) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              for (final item in [
                ('$diseases', tr('Suivis', 'متابعات')),
                ('$measures', tr('Mesures', 'قياسات')),
                ('$reminders', tr('Rappels du jour', 'تذكيرات اليوم')),
              ])
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${item.$1} ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: item.$2),
                    ],
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        );
      }
      return MsCard(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final item in [
              ('$diseases', tr('Suivis', 'متابعات')),
              ('$measures', tr('Mesures', 'قياسات')),
              ('$reminders', tr('Rappels du jour', 'تذكيرات اليوم')),
            ])
              Expanded(
                child: Column(
                  children: [
                    Text(
                      item.$1,
                      style: const TextStyle(
                        fontSize: 24,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      item.$2,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.action,
    required this.onTap,
  });
  final String title, action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 12),
    child: OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      spacing: 8,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    ),
  );
}

class _FollowupCard extends StatelessWidget {
  const _FollowupCard({
    required this.disease,
    this.latest,
    required this.onOpen,
    required this.onMeasure,
    required this.onHistory,
  });
  final String disease;
  final Map<String, dynamic>? latest;
  final VoidCallback onOpen, onMeasure, onHistory;
  @override
  Widget build(BuildContext context) {
    final color = disease == 'Diabète'
        ? AppColors.primary
        : disease == 'Hypertension'
        ? const Color(0xFF98506A)
        : AppColors.accent;
    return MsCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            onTap: onOpen,
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                disease == 'Diabète'
                    ? Icons.water_drop_outlined
                    : disease == 'Hypertension'
                    ? Icons.favorite_border_rounded
                    : Icons.air_rounded,
                color: color,
                size: 23,
              ),
            ),
            title: Text(
              diseaseLabel(disease),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(tr('Votre suivi personnel', 'متابعتك الشخصية')),
            trailing: Icon(
              isArabic
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
              color: AppColors.textTertiary,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  latest == null
                      ? tr('Aucune mesure', 'لا قياسات')
                      : measurementLabel(latest!),
                  style: TextStyle(
                    fontSize: latest == null ? 16 : 24,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: latest == null
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  latest != null
                      ? MaterialLocalizations.of(context).formatMediumDate(
                          DateTime.parse(latest!['date'] as String),
                        )
                      : tr(
                          'Votre première mesure commence ici.',
                          'قياسك الأول يبدأ هنا.',
                        ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final buttons = [
                      OutlinedButton.icon(
                        onPressed: onMeasure,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(tr('Mesurer', 'قياس')),
                      ),
                      TextButton.icon(
                        onPressed: onHistory,
                        icon: const Icon(Icons.history_rounded, size: 18),
                        label: Text(tr('Historique', 'السجل')),
                      ),
                    ];
                    if (MediaQuery.textScalerOf(context).scale(14) > 20 ||
                        constraints.maxWidth < 270) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: buttons,
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: buttons[0]),
                        const SizedBox(width: 8),
                        Expanded(child: buttons[1]),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.onGo});
  final void Function(String) onGo;
  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    final items = [
      (
        tr('FAQ médicale', 'الأسئلة الطبية الشائعة'),
        tr('Réponses générales validées', 'إجابات عامة مصادق عليها'),
        Icons.help_outline_rounded,
        '/patient/faq',
        AppColors.primarySoft,
        AppColors.primary,
      ),
      (
        tr('Mes documents', 'وثائقي'),
        tr(
          '${store.list('documents').length} enregistrés',
          '${store.list('documents').length} محفوظة',
        ),
        Icons.description_outlined,
        '/patient/documents',
        AppColors.lavender,
        const Color(0xFF655284),
      ),
      (
        tr('Mes questions', 'أسئلتي'),
        tr('Poser et suivre', 'طرح ومتابعة'),
        Icons.chat_bubble_outline_rounded,
        '/patient/ask',
        AppColors.accentSoft,
        AppColors.accent,
      ),
      (
        tr('Mon dossier', 'ملفي الطبي'),
        tr('Informations de santé', 'المعلومات الصحية'),
        Icons.folder_outlined,
        '/patient/record',
        AppColors.rose,
        const Color(0xFF98506A),
      ),
    ];
    return MsCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            ListTile(
              onTap: () => onGo(items[i].$4),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: items[i].$5,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(items[i].$3, color: items[i].$6, size: 22),
              ),
              title: Text(items[i].$1),
              subtitle: Text(items[i].$2),
              trailing: Icon(
                isArabic
                    ? Icons.chevron_left_rounded
                    : Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textTertiary,
              ),
            ),
            if (i < items.length - 1)
              const Divider(height: 1, indent: 20, endIndent: 20),
          ],
        ],
      ),
    );
  }
}
