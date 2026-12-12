import 'package:flutter/material.dart';

import '../app_language.dart';
import '../app_store.dart';
import '../theme/app_colors.dart';
import '../../features/specs/screen_spec.dart';
import 'language_button.dart';
import 'ms_bottom_nav.dart';
import 'figma_icon.dart';
import 'medisuivi_logo.dart';
import 'health_motif.dart';

/// Responsive Figma content column. The device supplies its own status bar.
class MsPage extends StatelessWidget {
  const MsPage({
    super.key,
    required this.route,
    required this.title,
    required this.children,
    this.subtitle,
    this.navKind = NavKind.none,
    this.navIndex = 0,
    this.showBack = true,
    this.centered = false,
  });
  final String route;
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final NavKind navKind;
  final int navIndex;
  final bool showBack;
  final bool centered;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    floatingActionButton: AppStore.instance.role == 'patient' &&
            (route == '/patient/home' || route == '/patient/ar-home')
        ? FloatingActionButton(
            heroTag: 'local-medgemma',
            tooltip: tr('Assistant IA', 'المساعد الذكي'),
            backgroundColor: AppColors.primaryDark,
            foregroundColor: Colors.white,
            elevation: 2,
            shape: const CircleBorder(),
            onPressed: () => Navigator.of(context).pushNamed('/patient/local-ai'),
            child: const SizedBox.square(
              dimension: 36,
              child: Stack(
                children: [
                  PositionedDirectional(
                    start: 2,
                    bottom: 2,
                    child: Icon(Icons.medical_services_outlined, size: 27),
                  ),
                  PositionedDirectional(
                    end: 0,
                    top: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.primaryDark,
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          color: AppColors.mint,
                          size: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        : null,
    bottomNavigationBar: MsBottomNav(kind: navKind, selectedIndex: navIndex),
    body: SafeArea(
      bottom: navKind == NavKind.none,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: route == '/patient/home' ? 1120 : 760,
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width >= 800 ? 32 : 20,
              16,
              MediaQuery.sizeOf(context).width >= 800 ? 32 : 20,
              36,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MsPageHeader(
                  route: route,
                  title: title,
                  subtitle: subtitle,
                  showBack: showBack,
                  centered: centered,
                ),
                const SizedBox(height: 24),
                ...children,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class MsPageHeader extends StatelessWidget {
  const MsPageHeader({
    super.key,
    required this.route,
    required this.title,
    this.subtitle,
    this.showBack = true,
    this.centered = false,
    this.stateIcon,
  });
  final String route, title;
  final String? subtitle;
  final bool showBack, centered;
  final IconData? stateIcon;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: centered
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          IconButton(
            tooltip: tx('Accueil'),
            onPressed: () => goHome(context, route),
            icon: const MediSuiviLogo(size: 32),
          ),
          if (MediaQuery.sizeOf(context).width >= 360 &&
              MediaQuery.textScalerOf(context).scale(14) < 20)
            const Text(
              'MediSuivi',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: AppColors.primaryDark,
              ),
            ),
          const Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: LanguageButton(),
            ),
          ),
          if (AppStore.instance.role == 'patient')
            IconButton(
              tooltip: tr('Notifications', 'الإشعارات'),
              onPressed: () =>
                  Navigator.of(context).pushNamed('/patient/notifications'),
              icon: const Icon(Icons.notifications_none_rounded, size: 22),
            ),
          if (AppStore.instance.role != null)
            IconButton(
              tooltip: tr('Se déconnecter', 'تسجيل الخروج'),
              icon: const Icon(Icons.logout, size: 20),
              onPressed: () async {
                final navigator = Navigator.of(context);
                try {
                  await AppStore.instance.signOut();
                } catch (_) {
                  /* Access already removed. */
                }
                if (!navigator.mounted) return;
                navigator.pushNamedAndRemoveUntil('/role', (_) => false);
              },
            ),
        ],
      ),
      const SizedBox(height: 14),
      if (centered && route == '/role') ...[
        SizedBox(
          width: 240,
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Positioned.fill(
                child: HealthMotif(color: AppColors.accent),
              ),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x26153A49),
                      blurRadius: 32,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: const MediSuiviLogo(size: 88),
              ),
            ],
          ),
        ),
        Text(
          tr('Votre santé,\nà votre rythme.', 'صحتك،\nعلى إيقاعك.'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineLarge
              ?.copyWith(fontSize: 34, height: 1.2, letterSpacing: -1),
        ),
        const SizedBox(height: 24),
      ],
      if (stateIcon != null) ...[
        const SizedBox(height: 24),
        Center(
          child: Container(
            width: 108,
            height: 108,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(stateIcon, size: 44, color: AppColors.textPrimary),
          ),
        ),
        const SizedBox(height: 28),
      ],
      Row(
        mainAxisAlignment: centered
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          if (showBack) ...[
            IconButton.filledTonal(
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primarySoft,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                fixedSize: const Size(42, 42),
              ),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  goHome(context, route);
                }
              },
              icon: FigmaIcon(
                route: route,
                name: 'imgBackIcon',
                fallback: isArabic ? Icons.chevron_right : Icons.chevron_left,
                mirror: isArabic,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Flexible(
            child: Text(
              title,
              textAlign: centered ? TextAlign.center : TextAlign.start,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontSize: centered && route == '/role'
                    ? 18
                    : showBack
                    ? 25
                    : 30,
                letterSpacing: -0.7,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 6),
        Text(
          subtitle!,
          textAlign: centered ? TextAlign.center : TextAlign.start,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    ],
  );
}
