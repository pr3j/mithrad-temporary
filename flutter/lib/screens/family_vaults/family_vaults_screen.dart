import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/routing/app_router.dart';
import '../../vault/providers/vault_provider.dart';
import '../../vault/vault_registry.dart';
import '../../shared/widgets/mithrad_card.dart';

/// Each vault here is a completely independent, separately-password-
/// protected vault — see vault_registry.dart's doc comment for the full
/// security-boundary explanation (ported from the desktop app's
/// vault_registry.rs). There is no shared master key between family
/// vaults, and no way to switch into one without its own password.
class FamilyVaultsScreen extends StatefulWidget {
  const FamilyVaultsScreen({super.key});

  @override
  State<FamilyVaultsScreen> createState() => _FamilyVaultsScreenState();
}

class _FamilyVaultsScreenState extends State<FamilyVaultsScreen> {
  List<VaultMeta> _vaults = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final vault = context.read<VaultProvider>();
    final registry = await vault.loadVaultRegistry();
    if (mounted) setState(() { _vaults = registry.vaults; _loading = false; });
  }

  Future<void> _createVault() async {
    final nameCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    final result = await showDialog<({String name, String password})>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('New Vault', style: AppTypography.textTheme.displaySmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Vault name'),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passwordCtrl,
              decoration: const InputDecoration(labelText: 'Master password'),
              obscureText: true,
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'This vault\'s own password — completely separate from '
                'every other vault\'s.',
                style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, (name: nameCtrl.text.trim(), password: passwordCtrl.text)),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    passwordCtrl.dispose();
    if (result == null || result.name.isEmpty || result.password.isEmpty) return;

    final vault = context.read<VaultProvider>();
    await vault.createFamilyVault(result.name, result.password);
    await _refresh();
  }

  Future<void> _openVault(VaultMeta meta) async {
    final passwordCtrl = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Unlock "${meta.name}"', style: AppTypography.textTheme.displaySmall),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: passwordCtrl,
                decoration: InputDecoration(labelText: 'Password', errorText: error),
                obscureText: true,
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final vault = context.read<VaultProvider>();
                final unlocked = await vault.unlock(passwordCtrl.text, vaultId: meta.vaultId);
                if (unlocked) {
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } else {
                  setDialogState(() => error = 'Incorrect password');
                }
              },
              child: const Text('Unlock'),
            ),
          ],
        ),
      ),
    );
    passwordCtrl.dispose();
    if (ok == true && mounted) {
      Navigator.pushReplacementNamed(context, AppRoute.vault.path);
    }
  }

  Future<void> _renameVault(VaultMeta meta) async {
    final nameCtrl = TextEditingController(text: meta.name);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Rename Vault', style: AppTypography.textTheme.displaySmall),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'New name'),
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (result == null || result.isEmpty || result == meta.name) return;
    final vault = context.read<VaultProvider>();
    await vault.renameFamilyVault(meta.vaultId, result);
    await _refresh();
  }

  /// Deleting a vault is irreversible and, in Family Mode, potentially
  /// destroys someone ELSE's entire vault -- every login, every TOTP
  /// secret, everything. A bare "are you sure?" dialog was the only thing
  /// standing between that and two taps, on a device other family members
  /// necessarily have physical access to (that's the whole point of the
  /// feature). Confidentiality between family vaults was always real
  /// (separate AES-256-GCM keys), but availability wasn't protected at
  /// all -- anyone with the device could destroy a vault they couldn't
  /// even read. This now requires the vault's own password, the same way
  /// unlocking it would, before deletion proceeds. That password check
  /// uses VaultProvider.verifyVaultPassword rather than unlock() so
  /// verifying a DIFFERENT vault than the one currently open doesn't
  /// silently switch the caller's active session out from under them.
  Future<void> _deleteVault(VaultMeta meta) async {
    if (meta.vaultId == 'default') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot delete the default vault')),
      );
      return;
    }

    final passwordCtrl = TextEditingController();
    String? error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Delete "${meta.name}"?', style: AppTypography.textTheme.displaySmall),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes every entry in this vault. This cannot be undone.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordCtrl,
                decoration: InputDecoration(
                  labelText: 'This vault\'s password',
                  errorText: error,
                ),
                obscureText: true,
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () async {
                final vault = context.read<VaultProvider>();
                final ok = await vault.verifyVaultPassword(passwordCtrl.text, vaultId: meta.vaultId);
                if (ok) {
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } else {
                  setDialogState(() => error = 'Incorrect password');
                }
              },
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
    passwordCtrl.dispose();
    if (confirmed != true) return;

    final vault = context.read<VaultProvider>();
    final wasActive = vault.currentVaultId == meta.vaultId || (vault.currentVaultId == null && meta.vaultId == 'default');
    final deleted = await vault.deleteVaultFromDisk(meta.vaultId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(deleted ? 'Deleted "${meta.name}"' : 'Could not delete "${meta.name}"')),
      );
    }
    await _refresh();
    // Only force a fresh unlock if the active vault was actually deleted --
    // deleteVaultFromDisk() only scrubs the in-memory vault/master key on
    // success, so a failed deletion leaves the vault (and its session)
    // fully intact and there's nothing to navigate away from.
    if (wasActive && deleted && mounted) {
      Navigator.pushNamedAndRemoveUntil(context, AppRoute.unlock.path, (route) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentId = context.watch<VaultProvider>().currentVaultId ?? 'default';

    return Scaffold(
      appBar: AppBar(
        title: Text('Vaults', style: AppTypography.textTheme.displaySmall),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Each vault has its own password and its own entries — '
                          'completely separate from the others.',
                          style: AppTypography.textTheme.bodySmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, color: AppColors.copperSecurity),
                        onPressed: _createVault,
                        tooltip: 'New vault',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _vaults.length,
                      itemBuilder: (ctx, i) {
                        final meta = _vaults[i];
                        final isActive = meta.vaultId == currentId;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: MithradCard(
                            onTap: isActive ? null : () => _openVault(meta),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: isActive
                                          ? AppColors.copperSecurity.withValues(alpha: 0.2)
                                          : AppColors.charcoalSoft.withValues(alpha: 0.3),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      isActive ? Icons.folder : Icons.folder_outlined,
                                      color: isActive ? AppColors.copperSecurity : AppColors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              meta.name,
                                              style: AppTypography.textTheme.bodyMedium?.copyWith(
                                                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                                              ),
                                            ),
                                            if (meta.isAdmin) ...[
                                              const SizedBox(width: 6),
                                              Icon(Icons.star, size: 14, color: AppColors.warning),
                                            ],
                                          ],
                                        ),
                                        Text(
                                          isActive ? 'Currently unlocked' : 'Tap to unlock',
                                          style: AppTypography.textTheme.labelSmall?.copyWith(
                                            color: isActive ? AppColors.copperSecurity : AppColors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.edit_outlined, size: 18, color: AppColors.onSurfaceVariant),
                                    onPressed: () => _renameVault(meta),
                                    tooltip: 'Rename',
                                  ),
                                  if (meta.vaultId != 'default')
                                    IconButton(
                                      icon: Icon(Icons.delete_outline, size: 18, color: AppColors.error),
                                      onPressed: () => _deleteVault(meta),
                                      tooltip: 'Delete',
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
