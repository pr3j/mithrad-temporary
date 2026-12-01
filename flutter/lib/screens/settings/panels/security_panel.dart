import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../providers/config_provider.dart';
import '../../../vault/providers/vault_provider.dart';
import '../../../shared/widgets/factory_reset_dialog.dart';
import '../../../shared/widgets/mithrad_card.dart';
import '../../forgot_password/recovery_layers_setup_screen.dart';

class SecurityPanel extends StatelessWidget {
  const SecurityPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final config = context.watch<AppConfig>();
    final vault = context.watch<VaultProvider>();

    return Scaffold(
      appBar: AppBar(title: Text('Security', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Text('Authentication', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecoveryLayersSetupScreen())),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.quiz_outlined, color: AppColors.copperSecurity),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Forgot Password Setup', style: AppTypography.textTheme.bodyMedium),
                          Text('Questions, backup passwords, or patterns for recovery',
                              style: AppTypography.textTheme.bodySmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: AppColors.onSurfaceVariant),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Lock Behavior', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.timer_outlined, color: AppColors.copperSecurity),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Auto-Lock Timeout', style: AppTypography.textTheme.bodyMedium),
                          Text('Lock vault after inactivity',
                              style: AppTypography.textTheme.bodySmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                    DropdownButton<int>(
                      value: config.autoLockMinutes,
                      dropdownColor: AppColors.surfaceContainer,
                      underline: const SizedBox(),
                      items: [1, 5, 15, 30, 60].map((m) => DropdownMenuItem(
                        value: m,
                        child: Text('${m}min', style: AppTypography.textTheme.labelSmall),
                      )).toList(),
                      onChanged: (v) => config.setAutoLockMinutes(v!),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Danger Zone', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.error,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.warning, color: AppColors.error),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Purge Vault Data', style: AppTypography.textTheme.bodyMedium),
                          Text('Permanently delete all entries',
                              style: AppTypography.textTheme.bodySmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _purgeVault(context, vault),
                      style: TextButton.styleFrom(foregroundColor: AppColors.error),
                      child: const Text('Purge'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Purge clears entries; this removes the vault itself so a new
            // one can be created. Ported from the desktop app's
            // File -> Factory Reset. Typed confirmation, same as desktop.
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.delete_forever, color: AppColors.error),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Factory Reset', style: AppTypography.textTheme.bodyMedium),
                          Text('Delete the vault and start over',
                              style: AppTypography.textTheme.bodySmall?.copyWith(
                                color: AppColors.onSurfaceVariant,
                              )),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => showFactoryResetDialog(context),
                      style: TextButton.styleFrom(foregroundColor: AppColors.error),
                      child: const Text('Reset'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _purgeVault(BuildContext context, VaultProvider vault) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Purge all entries?'),
        content: const Text('This permanently deletes every entry across all tiers. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              vault.purgeAllEntries();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('All entries purged'), duration: Duration(seconds: 2)),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Purge Everything'),
          ),
        ],
      ),
    );
  }
}
