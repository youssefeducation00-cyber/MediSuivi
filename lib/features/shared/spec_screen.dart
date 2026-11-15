import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/ms_bottom_nav.dart';
import '../../core/widgets/ms_components.dart';
import '../specs/screen_spec.dart';
import '../../core/app_store.dart';
import '../../core/auth_service.dart';
import '../../core/app_language.dart';
import '../../core/widgets/ms_page.dart';
import 'screen_runtime.dart';

class SpecScreen extends StatelessWidget {
  const SpecScreen({super.key, required this.spec});
  final ScreenSpec spec;

  static const setupSteps = {
    '/diseases': 1,
    '/general-info': 2,
    '/history-allergies': 3,
    '/treatments-setup': 4,
    '/tracking-settings': 5,
    '/documents-onboarding': 6,
  };

  @override
  Widget build(BuildContext context) => ScreenRuntime(
    spec: spec,
    builder: (context, runtime) => Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: MsBottomNav(
        kind: spec.navKind,
        selectedIndex: spec.navIndex,
      ),
      body: SafeArea(
        bottom: spec.navKind == NavKind.none,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: spec.navKind == NavKind.none ? 560 : 760,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Column(
                crossAxisAlignment: spec.centered
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  _Header(spec: spec),
                  const SizedBox(height: 24),
                  if (runtime.authError != null) ...[
                    Semantics(
                      key: runtime.errorAnchor,
                      liveRegion: true,
                      child: Container(
                        key: const ValueKey('auth-error'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          isArabic
                              ? runtime.authError!.ar
                              : runtime.authError!.fr,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (spec.route == '/moderator-2fa' &&
                      AppStore.instance.moderatorDemoCode != null)
                    Text(
                      tr(
                        'Simulation du second facteur, aucun SMS envoyé. Code démo : ${AppStore.instance.moderatorDemoCode}',
                        'محاكاة التحقق، لا يتم إرسال رسائل. رمز تجريبي: ${AppStore.instance.moderatorDemoCode}',
                      ),
                    ),
                  if (setupSteps.containsKey(spec.route)) ...[
                    Text(
                      tr(
                        'ÉTAPE ${setupSteps[spec.route]} SUR 6',
                        'الخطوة ${setupSteps[spec.route]} من 6',
                      ),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 0; i < 6; i++) ...[
                          Expanded(
                            child: Container(
                              height: 5,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(99),
                                color: i < setupSteps[spec.route]!
                                    ? AppColors.primary
                                    : AppColors.border,
                              ),
                            ),
                          ),
                          if (i < 5) const SizedBox(width: 6),
                        ],
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                  if (spec.route == '/tracking-settings')
                    ...runtime.trackingSections(context)
                  else
                    for (var i = 0; i < spec.blocks.length; i++)
                      if (spec.blocks[i].kind != BlockKind.state &&
                          !ScreenRuntimeState.optionalFields.contains(
                            spec.blocks[i].title,
                          ) &&
                          !(spec.blocks[i].kind == BlockKind.progress &&
                              (setupSteps.containsKey(spec.route) ||
                                  [
                                    '/patient-signup',
                                    '/verify-account',
                                  ].contains(spec.route)))) ...[
                        runtime.render(context, i) ??
                            _Block(
                              block: spec.blocks[i],
                              centered: spec.centered,
                            ),
                        if (i != spec.blocks.length - 1)
                          const SizedBox(height: 16),
                      ],
                  const SizedBox(height: 24),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 15,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AuthService.demoMode
                              ? tx(
                                  'Version locale de démonstration • services médicaux non connectés.',
                                )
                              : tr(
                                  AppStore.instance.role == 'patient'
                                      ? 'Vos informations sont enregistrées dans votre compte.'
                                      : 'Un espace personnel pour garder le fil de votre santé.',
                                  AppStore.instance.role == 'patient'
                                      ? 'معلوماتك محفوظة في حسابك.'
                                      : 'مساحة شخصية لمتابعة صحتك.',
                                ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.spec});
  final ScreenSpec spec;
  @override
  Widget build(BuildContext context) => MsPageHeader(
    route: spec.route,
    title: AuthService.instance.user != null && spec.route == '/patient/home'
        ? '${tr('Bonjour', 'مرحباً')} ${AppStore.instance.data['patientName'] ?? AuthService.instance.user!['first_name'] ?? ''}'
              .trim()
        : tx(spec.title),
    subtitle: spec.subtitle == null
        ? null
        : tx(
            spec.route == '/patient/home'
                ? '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}'
                : spec.subtitle!,
          ),
    showBack:
        spec.showBack && !spec.blocks.any((b) => b.kind == BlockKind.state),
    centered: spec.centered,
    stateIcon: spec.blocks
        .where((b) => b.kind == BlockKind.state)
        .firstOrNull
        ?.icon,
  );
}

class _Block extends StatelessWidget {
  const _Block({required this.block, required this.centered});
  final BlockSpec block;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    switch (block.kind) {
      case BlockKind.hero:
        return MsHeroCard(
          title: block.title ?? '',
          subtitle: block.subtitle,
          items: block.items,
        );
      case BlockKind.info:
        return MsInfoCard(
          title: block.title,
          subtitle: block.subtitle,
          icon: block.icon,
        );
      case BlockKind.stats:
        return MsStatRow(items: block.items);
      case BlockKind.field:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (block.title != null) ...[
              Text(
                tx(block.title!),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 7),
            ],
            TextFormField(
              initialValue: block.value == null ? null : tx(block.value),
              obscureText: block.obscure,
              decoration: InputDecoration(hintText: tx(block.subtitle)),
            ),
          ],
        );
      case BlockKind.pills:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (block.title != null) ...[
              Text(
                tx(block.title!),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < block.items.length; i++)
                  MsPill(
                    label: block.items[i].title,
                    filled: i == 0 && block.primary,
                  ),
              ],
            ),
          ],
        );
      case BlockKind.cards:
        return MsSpecCardList(items: block.items);
      case BlockKind.progress:
        return MsProgressCard(
          label: block.title ?? 'Progression',
          progress: block.progress ?? 0,
          caption: block.subtitle,
        );
      case BlockKind.button:
        final action = block.actions.isNotEmpty
            ? block.actions.first
            : SpecAction(label: block.title ?? 'Continuer');
        return ElevatedButton(
          onPressed: action.route == null
              ? null
              : () => Navigator.of(context).pushNamed(action.route!),
          child: Text(tx(action.label)),
        );
      case BlockKind.chart:
        return MsSimpleChart(title: block.title ?? 'Tendance 7 jours');
      case BlockKind.state:
        return MsStateIcon(icon: block.icon ?? Icons.info_outline_rounded);
      case BlockKind.choices:
        return Column(
          children: [
            for (var i = 0; i < block.items.length; i++) ...[
              InkWell(
                borderRadius: BorderRadius.circular(i == 1 ? 22 : 18),
                onTap: block.items[i].route == null
                    ? null
                    : () =>
                          Navigator.of(context)
                              .pushNamed(block.items[i].route!),
                child: MsCard(
                  radius: i == 1 ? 22 : 18,
                  color: AppColors.surface,
                  border: true,
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          block.items[i].icon ?? Icons.circle_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tx(block.items[i].title),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (block.items[i].subtitle != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                tx(block.items[i].subtitle!),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              if (i != block.items.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      case BlockKind.sectionTitle:
        return Text(
          tx(block.title ?? ''),
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: Theme.of(context).textTheme.titleLarge,
        );
      case BlockKind.text:
        return Column(
          crossAxisAlignment: centered
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          children: [
            if (block.title != null)
              Text(
                tx(block.title!),
                textAlign: centered ? TextAlign.center : TextAlign.start,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            if (block.subtitle != null) ...[
              if (block.title != null) const SizedBox(height: 5),
              Text(
                tx(block.subtitle!),
                textAlign: centered ? TextAlign.center : TextAlign.start,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
            ],
          ],
        );
      case BlockKind.spacer:
        return SizedBox(height: block.height ?? 20);
    }
  }
}
