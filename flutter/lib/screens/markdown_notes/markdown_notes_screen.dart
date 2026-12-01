import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';

class MarkdownNotesScreen extends StatelessWidget {
  final String notes;

  const MarkdownNotesScreen({super.key, required this.notes});

  @override
  Widget build(BuildContext context) {
    final lines = notes.split('\n');

    return Scaffold(
      appBar: AppBar(title: Text('Notes', style: AppTypography.textTheme.displaySmall)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in lines) ...[
              if (line.startsWith('# '))
                Text(line.substring(2), style: AppTypography.textTheme.displayMedium)
              else if (line.startsWith('## '))
                Text(line.substring(3), style: AppTypography.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ))
              else if (line.startsWith('### '))
                Text(line.substring(4), style: AppTypography.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ))
              else if (line.startsWith('- ') || line.startsWith('* '))
                _BulletItem(text: line.substring(2))
              else if (line.trim().isEmpty)
                const SizedBox(height: 8)
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(line, style: AppTypography.textTheme.bodyMedium),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BulletItem extends StatelessWidget {
  final String text;

  const _BulletItem({required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, left: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• ', style: AppTypography.textTheme.bodyMedium?.copyWith(
            color: AppColors.copperSecurity,
          )),
          Expanded(child: Text(text, style: AppTypography.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
