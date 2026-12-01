import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

class MithradSectionHeader extends StatelessWidget {
  final String label;
  final String? description;

  const MithradSectionHeader({super.key, required this.label, this.description});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: AppTypography.textTheme.labelSmall?.copyWith(
            color: AppColors.onSurfaceVariant,
            letterSpacing: 0.1,
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 4),
          Text(
            description!,
            style: AppTypography.textTheme.bodySmall?.copyWith(
              color: AppColors.outline,
            ),
          ),
        ],
      ],
    );
  }
}
