import '../app_language.dart';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../../features/specs/screen_spec.dart';

const _cardShadow = BoxShadow(
  color: Color(0x08192D44),
  offset: Offset(0, 4),
  blurRadius: 16,
);

class MsCard extends StatelessWidget {
  const MsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 24,
    this.color = AppColors.surface,
    this.border = true,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color color;
  final bool border;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: border ? Border.all(color: AppColors.border) : null,
        boxShadow: shadow ? const [_cardShadow] : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class MsPill extends StatelessWidget {
  const MsPill({
    super.key,
    required this.label,
    this.filled = false,
    this.danger = false,
  });

  final String label;
  final bool filled;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: danger
            ? AppColors.rose
            : filled
            ? AppColors.primary
            : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        tx(label),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: danger
              ? AppColors.danger
              : filled
              ? Colors.white
              : AppColors.primary,
        ),
      ),
    );
  }
}

class MsEmptyState extends StatelessWidget {
  const MsEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title, subtitle;

  @override
  Widget build(BuildContext context) => MsCard(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            color: AppColors.accentSoft,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: AppColors.accent, size: 30),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    ),
  );
}

class MsInfoCard extends StatelessWidget {
  const MsInfoCard({super.key, this.title, this.subtitle, this.icon});

  final String? title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.accent, size: 20),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(
                    tx(title!),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                if (title != null && subtitle != null)
                  const SizedBox(height: 4),
                if (subtitle != null)
                  Text(
                    tx(subtitle!),
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MsStatRow extends StatelessWidget {
  const MsStatRow({super.key, required this.items});

  final List<SpecItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final minimumWidth =
            100 * MediaQuery.textScalerOf(context).scale(11) / 11;
        final columns = ((constraints.maxWidth + 8) / (minimumWidth + 8))
            .floor()
            .clamp(1, items.length);
        final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: width,
                child: MsCard(
                  radius: 22,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx(items[i].value ?? '0'),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tx(items[i].title),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class MsProgressCard extends StatelessWidget {
  const MsProgressCard({
    super.key,
    required this.label,
    required this.progress,
    this.caption,
  });

  final String label;
  final double progress;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final percent = (progress * 100).round();
    return MsCard(
      border: true,
      shadow: false,
      radius: 15,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx(label),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                tx('$percent %'),
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              color: AppColors.primary,
              backgroundColor: AppColors.surfaceSoft,
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 8),
            Text(tx(caption!), style: const TextStyle(fontSize: 11)),
          ],
        ],
      ),
    );
  }
}

class MsSpecCardList extends StatelessWidget {
  const MsSpecCardList({super.key, required this.items});

  final List<SpecItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: items[i].route == null
                ? null
                : () => Navigator.of(context).pushNamed(items[i].route!),
            child: MsCard(
              border: true,
              radius: 18,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  if (items[i].icon != null) ...[
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        items[i].icon,
                        color: AppColors.primary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx(items[i].title),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (items[i].value != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            tx(items[i].value!),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                        if (items[i].subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            tx(items[i].subtitle!),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textTertiary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (items[i].badge != null) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: MsPill(
                        label: items[i].badge!,
                        filled: items[i].badge == 'À valider',
                      ),
                    ),
                  ] else if (items[i].route != null)
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textTertiary,
                    ),
                ],
              ),
            ),
          ),
          if (i != items.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class MsHeroCard extends StatelessWidget {
  const MsHeroCard({
    super.key,
    required this.title,
    this.subtitle,
    this.items = const [],
  });

  final String title;
  final String? subtitle;
  final List<SpecItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A07264A),
            offset: Offset(0, 8),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subtitle != null)
            Text(
              tx(subtitle!),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (subtitle != null) const SizedBox(height: 10),
          Text(
            tx(title),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (items.isNotEmpty) const SizedBox(height: 12),
          for (final item in items) ...[
            Row(
              children: [
                const Icon(Icons.circle, size: 8, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tx(item.title),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
                if (item.value != null)
                  Text(
                    tx(item.value!),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (item != items.last) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class MsSimpleChart extends StatelessWidget {
  const MsSimpleChart({super.key, this.title = 'Tendance 7 jours'});

  final String title;

  @override
  Widget build(BuildContext context) {
    const heights = [42.0, 62.0, 54.0, 84.0, 70.0, 96.0, 82.0];
    const days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    return MsCard(
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx(title),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const MsPill(label: 'Stable'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < heights.length; i++)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          width: 26,
                          height: heights[i],
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          tx(days[i]),
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class MsStateIcon extends StatelessWidget {
  const MsStateIcon({super.key, required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 108,
        height: 108,
        decoration: const BoxDecoration(
          color: AppColors.primarySoft,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 44, color: AppColors.primary),
      ),
    );
  }
}
