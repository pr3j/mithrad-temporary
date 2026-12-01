import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/mithrad_card.dart';

class VaultPanel extends StatelessWidget {
  const VaultPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Vault', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Text('Import', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            _ImportOption(
              icon: Icons.abc,
              label: 'Bitwarden (.csv/.json)',
              description: 'Import from Bitwarden export',
              onTap: () {},
            ),
            _ImportOption(
              icon: Icons.lock_outline,
              label: 'LastPass (.csv)',
              description: 'Import from LastPass export',
              onTap: () {},
            ),
            _ImportOption(
              icon: Icons.vpn_key_outlined,
              label: '1Password (.1pif/.csv)',
              description: 'Import from 1Password export',
              onTap: () {},
            ),
            _ImportOption(
              icon: Icons.description_outlined,
              label: 'Mithrad (.json/.csv)',
              description: 'Import from another Mithrad vault',
              onTap: () {},
            ),
            const SizedBox(height: 24),
            Text('Export', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.download_outlined),
                label: Text('Export Vault as JSON'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: const BorderSide(color: AppColors.copperSecurity),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.download),
                label: Text('Export Vault as CSV'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: const BorderSide(color: AppColors.copperSecurity),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Trash', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.delete_outline, color: AppColors.copperSecurity),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Deleted Entries', style: AppTypography.textTheme.bodyMedium),
                          Text('View and restore recently deleted',
                              style: AppTypography.textTheme.bodySmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: AppColors.outline),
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

class _ImportOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;

  const _ImportOption({
    required this.icon,
    required this.label,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MithradCard(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: AppColors.copperSecurity, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTypography.textTheme.bodyMedium),
                    Text(description, style: AppTypography.textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    )),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.outline),
            ],
          ),
        ),
      ),
    );
  }
}
