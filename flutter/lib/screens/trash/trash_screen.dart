import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../vault/models/entry.dart';
import '../../vault/providers/vault_provider.dart';

class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text('Trash', style: AppTypography.textTheme.displaySmall),
        actions: [
          if (vault.trashCount > 0)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Empty Trash',
              onPressed: () => _confirmEmpty(context, vault),
            ),
        ],
      ),
      body: vault.trashEntries.isEmpty
          ? const Center(child: Text('Trash is empty'))
          : ListView.builder(
              padding: const EdgeInsets.all(24),
              itemCount: vault.trashEntries.length,
              itemBuilder: (_, i) {
                final entry = vault.trashEntries[i];
                return _TrashItem(entry: entry, vault: vault);
              },
            ),
    );
  }

  void _confirmEmpty(BuildContext context, VaultProvider vault) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Empty Trash', style: AppTypography.textTheme.displaySmall),
        content: const Text('Permanently delete all trashed entries?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              vault.emptyTrash();
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Empty'),
          ),
        ],
      ),
    );
  }
}

class _TrashItem extends StatelessWidget {
  final Entry entry;
  final VaultProvider vault;

  const _TrashItem({required this.entry, required this.vault});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MithradCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon( _iconForKind(entry.entryKind), color: AppColors.copperSecurity),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.title, style: AppTypography.textTheme.bodyMedium),
                    Text(entry.username, style: AppTypography.textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceVariant,
                    )),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.restore_outlined, color: AppColors.copperSecurity),
                tooltip: 'Restore',
                onPressed: () => vault.restoreFromTrash(entry.id),
              ),
              IconButton(
                icon: Icon(Icons.delete_forever_outlined, color: AppColors.error),
                tooltip: 'Delete permanently',
                onPressed: () => vault.permanentDelete(entry.id),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForKind(EntryKind k) => switch (k) {
    EntryKind.login => Icons.vpn_key_outlined,
    EntryKind.creditCard => Icons.credit_card_outlined,
    EntryKind.identity => Icons.badge_outlined,
    EntryKind.sshKey => Icons.terminal_outlined,
    EntryKind.secureNote => Icons.note_outlined,
    EntryKind.folder => Icons.folder_outlined,
  };
}
