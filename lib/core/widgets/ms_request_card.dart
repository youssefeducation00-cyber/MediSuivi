import 'package:flutter/material.dart';

import '../app_language.dart';
import '../theme/app_colors.dart';
import 'ms_components.dart';

class MsRequestCard extends StatelessWidget {
  const MsRequestCard({
    super.key,
    required this.id,
    required this.question,
    required this.disease,
    required this.status,
    required this.onTap,
    this.rejected = false,
    this.trailing,
  });
  final String id, question, disease, status;
  final VoidCallback onTap;
  final bool rejected;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: MsCard(
        border: true,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    id,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: MsPill(
                    label: status,
                    danger: rejected,
                    filled: status == tx('À valider'),
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 4), trailing!],
              ],
            ),
            const SizedBox(height: 12),
            Text(
              question,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            MsPill(label: diseaseLabel(disease)),
          ],
        ),
      ),
    ),
  );
}
