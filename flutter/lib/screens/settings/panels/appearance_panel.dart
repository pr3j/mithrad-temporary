import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/mithrad_card.dart';

class AppearancePanel extends StatelessWidget {
  const AppearancePanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Appearance', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Theme', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.dark_mode, color: AppColors.copperSecurity),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Dark Mode', style: AppTypography.textTheme.bodyMedium),
                          Text('Dark theme always active',
                              style: AppTypography.textTheme.bodySmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                    const Icon(Icons.check, color: AppColors.copperSecurity),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Typography', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FontPreview('Oswald', 'Headlines', AppTypography.textTheme.displaySmall!),
                    Divider(color: AppColors.outlineVariant),
                    _FontPreview('Literata', 'Body text', AppTypography.textTheme.bodyMedium!),
                    Divider(color: AppColors.outlineVariant),
                    _FontPreview('JetBrains Mono', 'Labels & Code', AppTypography.textTheme.labelLarge!),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Card Radius', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.rounded_corner, color: AppColors.copperSecurity),
                    const SizedBox(width: 12),
                    Text('24px', style: AppTypography.textTheme.bodyMedium),
                    const Spacer(),
                    Text('Default', style: AppTypography.textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    )),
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

class _FontPreview extends StatelessWidget {
  final String name;
  final String usage;
  final TextStyle style;

  const _FontPreview(this.name, this.usage, this.style);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: style.copyWith(fontSize: 16)),
                Text(usage, style: AppTypography.textTheme.bodySmall?.copyWith(
                  color: AppColors.onSurfaceVariant,
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
