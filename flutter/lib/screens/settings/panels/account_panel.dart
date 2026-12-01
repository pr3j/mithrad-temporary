import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/mithrad_card.dart';

class AccountPanel extends StatelessWidget {
  const AccountPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Account', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: AppColors.copperSecurity.withValues(alpha: 0.2),
                      child: const Icon(Icons.person, color: AppColors.copperSecurity, size: 32),
                    ),
                    const SizedBox(height: 12),
                    Text('Admin', style: AppTypography.textTheme.bodyLarge),
                    Text('admin@mithrad.local', style: AppTypography.textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    )),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            _Field(label: 'Display Name', value: 'Admin'),
            const SizedBox(height: 12),
            _Field(label: 'Email', value: 'admin@mithrad.local'),
            const SizedBox(height: 12),
            _Field(label: 'Role', value: 'Operator'),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.edit_outlined),
                label: Text('Edit Profile'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: const BorderSide(color: AppColors.copperSecurity),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final String label;
  final String value;

  const _Field({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return MithradCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(
              color: AppColors.onSurfaceVariant,
            )),
            const SizedBox(height: 4),
            Text(value, style: AppTypography.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
