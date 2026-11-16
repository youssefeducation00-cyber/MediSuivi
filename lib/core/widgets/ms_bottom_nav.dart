import '../app_language.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../../features/specs/screen_spec.dart';

class MsBottomNav extends StatelessWidget {
  const MsBottomNav({
    super.key,
    required this.kind,
    required this.selectedIndex,
  });

  final NavKind kind;
  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    if (kind == NavKind.none) return const SizedBox.shrink();
    final scaledLabelSize = MediaQuery.textScalerOf(context).scale(11);
    final itemHeight = math.max(64.0, 30.0 + scaledLabelSize * 1.8 * 2);

    final items = switch (kind) {
      NavKind.patient => const [
        ('Accueil', Icons.home_outlined, '/patient/home'),
        ('Suivi', Icons.monitor_heart_outlined, '/patient/tracking'),
        ('Questions', Icons.chat_bubble_outline_rounded, '/patient/ask'),
        ('Dossier', Icons.folder_outlined, '/patient/record'),
        ('FAQ', Icons.help_outline_rounded, '/patient/faq'),
      ],
      NavKind.moderator => const [
        ('File', Icons.list_alt_rounded, '/moderator/queue'),
        ('Demandes', Icons.receipt_long_outlined, '/moderator/request'),
        ('FAQ', Icons.help_outline_rounded, '/moderator/faq'),
        ('Profil', Icons.person_outline_rounded, '/moderator/activity'),
      ],
      NavKind.doctor => const [
        ('Demandes', Icons.receipt_long_outlined, '/doctor/requests'),
        ('Dossier', Icons.folder_outlined, '/doctor/context'),
        ('FAQ', Icons.help_outline_rounded, '/doctor/faq-validation'),
        ('Profil', Icons.person_outline_rounded, '/doctor/profile'),
      ],
      NavKind.none => const <(String, IconData, String)>[],
    };

    return ColoredBox(
      color: AppColors.background,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              height: itemHeight + 14,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0A192D44),
                    offset: Offset(0, 4),
                    blurRadius: 18,
                  ),
                ],
              ),
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == selectedIndex,
                        button: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            if (ModalRoute.of(context)?.settings.name !=
                                items[i].$3) {
                              Navigator.of(context)
                                  .pushReplacementNamed(items[i].$3);
                            }
                          },
                          child: Container(
                            height: itemHeight,
                            decoration: BoxDecoration(
                              color: i == selectedIndex
                                  ? AppColors.primaryDark
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  items[i].$2,
                                  size: 23,
                                  color: i == selectedIndex
                                      ? Colors.white
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tx(items[i].$1),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    height: 1.3,
                                    fontWeight: i == selectedIndex
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: i == selectedIndex
                                        ? Colors.white
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
