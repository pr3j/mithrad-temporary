import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../services/backup_service.dart';
import '../../../vault/providers/vault_provider.dart';
import '../../../shared/widgets/mithrad_card.dart';

class BackupPanel extends StatefulWidget {
  const BackupPanel({super.key});

  @override
  State<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends State<BackupPanel> {
  @override
  Widget build(BuildContext context) {
    final backup = BackupService.instance;
    final vault = context.watch<VaultProvider>();

    return Scaffold(
      appBar: AppBar(title: Text('Backup', style: AppTypography.textTheme.displaySmall)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            Text('Seed B Backup', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.key, color: AppColors.copperSecurity),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Backup Seed', style: AppTypography.textTheme.bodyMedium),
                              Text('512-bit independent backup key',
                                  style: AppTypography.textTheme.bodySmall?.copyWith(
                                    color: AppColors.onSurfaceVariant,
                                  )),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _exportSeedB(context, vault),
                        icon: const Icon(Icons.download),
                        label: Text('Export Seed B'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _restoreFromSeedB(context, vault),
                        icon: const Icon(Icons.upload),
                        label: Text('Restore from Seed B'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.copperSecurity,
                          side: const BorderSide(color: AppColors.copperSecurity),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('File Backup', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _createBackup(context, vault),
                icon: const Icon(Icons.backup),
                label: Text('Create Backup File'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _restoreFromSeedB(context, vault),
                icon: const Icon(Icons.restore),
                label: Text('Restore from Backup'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.copperSecurity,
                  side: const BorderSide(color: AppColors.copperSecurity),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Auto-Backup', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.schedule, color: AppColors.copperSecurity),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Scheduled Backups', style: AppTypography.textTheme.bodyMedium),
                              Text(backup.config.enabled
                                  ? 'Every ${backup.config.intervalMinutes} minutes'
                                  : 'Automatically backup on schedule',
                                  style: AppTypography.textTheme.bodySmall?.copyWith(
                                    color: AppColors.onSurfaceVariant,
                                  )),
                            ],
                          ),
                        ),
                        Switch(
                          value: backup.config.enabled,
                          onChanged: (v) => backup.setEnabled(v),
                          activeTrackColor: AppColors.copperSecurity,
                        ),
                      ],
                    ),
                    if (backup.config.enabled) ...[
                      const SizedBox(height: 16),
                      Text('Interval (minutes)', style: AppTypography.textTheme.labelSmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        value: backup.config.intervalMinutes,
                        dropdownColor: AppColors.surfaceContainer,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: const [
                          DropdownMenuItem(value: 1, child: Text('1 min')),
                          DropdownMenuItem(value: 5, child: Text('5 min')),
                          DropdownMenuItem(value: 15, child: Text('15 min')),
                          DropdownMenuItem(value: 30, child: Text('30 min')),
                          DropdownMenuItem(value: 60, child: Text('60 min')),
                        ],
                        onChanged: (v) {
                          if (v != null) backup.setInterval(v);
                        },
                      ),
                    ],
                    if (backup.config.lastBackupPath != null) ...[
                      const SizedBox(height: 12),
                      Text('Last backup: ${backup.config.lastBackupPath!.split('/').last.split('\\').last}',
                          style: AppTypography.textTheme.labelSmall?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          )),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Backup History', style: AppTypography.textTheme.bodyLarge?.copyWith(
              color: AppColors.copperSecurity,
            )),
            const SizedBox(height: 12),
            const _BackupHistory(),
          ],
        ),
      ),
    );
  }

  Future<void> _createBackup(BuildContext context, VaultProvider vault) async {
    if (!vault.hasRealVault) {
      _showSnack(context, 'Unlock the real vault first');
      return;
    }
    try {
      final bundle = await vault.buildBackupBundle();
      if (bundle == null) throw Exception('Nothing to back up');
      final path = await BackupService.instance.saveBackup(bundle, vault.vault!.seedB);
      _showSnack(context, 'Full backup saved: $path');
      setState(() {});
    } catch (e) {
      _showSnack(context, 'Backup failed: $e');
    }
  }

  Future<void> _exportSeedB(BuildContext context, VaultProvider vault) async {
    if (!vault.hasRealVault) return;
    final seed = vault.vault!.seedB;
    final hex = seed.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    if (!context.mounted) return;
    // Shown on-screen only — deliberately NOT written to a file. A file
    // sitting in public storage next to the encrypted backup it unlocks
    // defeats the point of encrypting the backup at all. Copy it
    // somewhere you actually keep it separate from this device.
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Backup Seed', style: AppTypography.textTheme.displaySmall),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This is the only thing that can open your backups — not your '
              'master password. Keep it somewhere separate from this device.',
              style: AppTypography.textTheme.bodySmall?.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SelectableText(hex, style: AppTypography.textTheme.bodySmall?.copyWith(fontFamily: 'monospace')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: hex));
              Navigator.pop(ctx);
              _showSnack(context, 'Copied — paste it somewhere safe, then clear your clipboard');
            },
            child: const Text('Copy'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _restoreFromSeedB(BuildContext context, VaultProvider vault) async {
    if (!vault.hasRealVault) {
      _showSnack(context, 'Unlock the real vault first');
      return;
    }
    final backups = await BackupService.instance.listBackups();
    if (backups.isEmpty) {
      _showSnack(context, 'No backup files found');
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
      _showSnack(context, 'That doesn\'t look like a valid seed');
      return;
    }

    final bundle = await BackupService.instance.restoreFromBackup(result.path, seedB);
    if (bundle == null) {
      _showSnack(context, 'Wrong seed, or the backup is corrupted');
      return;
    }
    if (!context.mounted) return;
    final ok = await vault.restoreFromBackupBundle(bundle);
    _showSnack(context, ok ? 'Backup restored successfully' : 'Failed to restore backup');
  }

  void _showSnack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }
}

class _BackupHistory extends StatefulWidget {
  const _BackupHistory();

  @override
  State<_BackupHistory> createState() => _BackupHistoryState();
}

class _BackupHistoryState extends State<_BackupHistory> {
  List<File> _backups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await BackupService.instance.listBackups();
    if (mounted) setState(() { _backups = list.take(20).toList(); _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_backups.isEmpty) {
      return MithradCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No backups yet', style: AppTypography.textTheme.bodySmall?.copyWith(
            color: AppColors.onSurfaceVariant,
          )),
        ),
      );
    }
    return Column(
      children: _backups.map((f) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: MithradCard(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.description_outlined, color: AppColors.copperSecurity, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    f.path.split('/').last.split('\\').last,
                    style: AppTypography.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      )).toList(),
    );
  }
}