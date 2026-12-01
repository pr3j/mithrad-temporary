import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/routing/app_router.dart';
import '../../providers/auth/auth_provider.dart';
import '../../services/backup_service.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/providers/vault_provider.dart';

/// Two genuine recovery paths, not three fake ones. "Import Backup File"
/// used to be a separate broken flow reading a raw plaintext JSON dump
/// directly, and "Seed B Recovery" was a dialog that collected the seed
/// but then called recovery with an empty list regardless of what was
/// typed — both silently claimed success either way. Consolidated onto
/// the one real, working backup-restore path (BackupService + seedB,
/// same as backup_panel.dart) and the one real Shamir path
/// (VaultProvider.recoverWithShares).
class RecoveryScreen extends StatelessWidget {
  const RecoveryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Recovery', style: AppTypography.textTheme.displaySmall),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Emergency Access',
              style: AppTypography.textTheme.displayMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Both of these need a real vault to already be unlocked — '
              'recovery restores INTO the current vault, it doesn\'t open a '
              'vault with no password at all.',
              style: AppTypography.textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            _RecoveryOption(
              icon: Icons.file_upload_outlined,
              title: 'Restore from Backup',
              description: 'From a backup file + its seed (shown once when the backup was made)',
              onTap: () => _restoreFromBackup(context),
            ),
            const SizedBox(height: 12),
            _RecoveryOption(
              icon: Icons.hub_outlined,
              title: 'Shamir Recovery',
              description: 'Combine recovery shares from setup to regain access without your password',
              onTap: () => _showShareDialog(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _restoreFromBackup(BuildContext context) async {
    final vault = context.read<VaultProvider>();
    if (!vault.hasRealVault) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unlock the real vault first')),
      );
      return;
    }
    final backups = await BackupService.instance.listBackups();
    if (backups.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No backup files found')),
        );
      }
      return;
    }
    if (!context.mounted) return;

    final seedController = TextEditingController();
    String? selectedPath;
    final result = await showDialog<({String path, String seedHex})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Restore from Backup', style: AppTypography.textTheme.displaySmall),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Select a backup file:', style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant)),
                const SizedBox(height: 8),
                ...backups.take(10).map((f) => RadioListTile<String>(
                  value: f.path,
                  groupValue: selectedPath,
                  dense: true,
                  title: Text(f.path.split('/').last.split('\\').last, style: AppTypography.textTheme.bodySmall),
                  onChanged: (v) => setDialogState(() => selectedPath = v),
                )),
                const SizedBox(height: 12),
                Text('Paste the backup seed:', style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant)),
                const SizedBox(height: 8),
                TextField(
                  controller: seedController,
                  style: AppTypography.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                  decoration: const InputDecoration(hintText: 'hex string'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            TextButton(
              onPressed: selectedPath == null || seedController.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, (path: selectedPath!, seedHex: seedController.text.trim())),
              child: const Text('Restore'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;

    List<int> seedB;
    try {
      final clean = result.seedHex.length.isOdd ? '0${result.seedHex}' : result.seedHex;
      seedB = [for (var i = 0; i < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16)];
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That doesn\'t look like a valid seed')),
      );
      return;
    }

    final bundle = await BackupService.instance.restoreFromBackup(result.path, seedB);
    if (bundle == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Wrong seed, or the backup is corrupted')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    final ok = await vault.restoreFromBackupBundle(bundle);
    if (ok && context.mounted) {
      Navigator.pushReplacementNamed(context, AppRoute.vault.path);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to restore backup')),
      );
    }
  }

  Future<void> _showShareDialog(BuildContext context) async {
    final controllers = List.generate(5, (_) => TextEditingController());
    final newPasswordController = TextEditingController();
    String? error;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Shamir Recovery', style: AppTypography.textTheme.displaySmall),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Paste your recovery shares (leave unused fields blank) and '
                  'choose a new master password.',
                  style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < controllers.length; i++) ...[
                  TextField(
                    controller: controllers[i],
                    style: AppTypography.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                    decoration: InputDecoration(labelText: 'Share ${i + 1}'),
                  ),
                  const SizedBox(height: 6),
                ],
                const SizedBox(height: 6),
                TextField(
                  controller: newPasswordController,
                  obscureText: true,
                  decoration: InputDecoration(labelText: 'New master password', errorText: error),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final shares = controllers.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();
                final newPassword = newPasswordController.text;
                if (shares.length < 2 || newPassword.isEmpty) {
                  setDialogState(() => error = 'Enter at least 2 shares and a new password');
                  return;
                }
                final vault = ctx.read<VaultProvider>();
                final ok = await vault.recoverWithShares(shares, newPassword);
                if (ok) {
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } else {
                  setDialogState(() => error = 'Recovery failed — check the shares and try again');
                }
              },
              child: const Text('Recover'),
            ),
          ],
        ),
      ),
    );

    for (final c in controllers) {
      c.dispose();
    }
    newPasswordController.dispose();

    if (result == true && context.mounted) {
      context.read<AuthProvider>().completeRecovery();
      Navigator.pushReplacementNamed(context, AppRoute.vault.path);
    }
  }
}

class _RecoveryOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _RecoveryOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MithradCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: AppColors.copperSecurity, size: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.textTheme.bodyLarge),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: AppTypography.textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.copperSecurity),
          ],
        ),
      ),
    );
  }
}
