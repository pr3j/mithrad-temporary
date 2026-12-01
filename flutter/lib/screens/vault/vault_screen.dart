import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../vault/models/entry.dart';
import '../../vault/models/tier.dart';
import '../../vault/providers/vault_provider.dart';
import '../../shared/widgets/entry_card.dart';
import '../../shared/widgets/folder_group.dart';
import '../../shared/widgets/mithrad_section_header.dart';
import '../pin_gate/pin_gate_screen.dart';

class VaultScreen extends StatelessWidget {
  const VaultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vault = context.watch<VaultProvider>();
    final currentId = vault.currentVaultId ?? 'default';

    return Scaffold(
      appBar: AppBar(
        title: Text('Vault', style: AppTypography.textTheme.displaySmall),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz),
            tooltip: 'Switch vault',
            onPressed: () => _showVaultSwitcher(context, currentId),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New entry',
            onPressed: () => _pickEntryType(context),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Row(
              children: [
                _TierTab(
                  label: 'LOW',
                  tier: Tier.low,
                  selected: vault.selectedTier == Tier.low,
                  color: AppColors.primary,
                  onTap: () => vault.selectTier(Tier.low),
                ),
                const SizedBox(width: 8),
                _TierTab(
                  label: 'MID',
                  tier: Tier.mid,
                  selected: vault.selectedTier == Tier.mid,
                  color: AppColors.secondary,
                  onTap: () => vault.selectTier(Tier.mid),
                ),
                const SizedBox(width: 8),
                _TierTab(
                  label: 'HIGH',
                  tier: Tier.high,
                  selected: vault.selectedTier == Tier.high,
                  color: AppColors.error,
                  onTap: () => vault.selectTier(Tier.high),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (!vault.isTierTimeWindowActive(vault.selectedTier))
            Expanded(child: _buildTimeBlockedTier(context, vault))
          else if (vault.tierNeedsPinPrompt(vault.selectedTier))
            Expanded(child: _buildLockedTier(context, vault))
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: MithradSectionHeader(
                label: '${vault.currentSlotEntries.length} ENTRIES',
                description: 'Security tier ${vault.selectedTier.label}',
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: vault.currentSlotEntries.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.vpn_key_outlined, color: AppColors.outline, size: 48),
                          const SizedBox(height: 12),
                          Text('No entries', style: AppTypography.textTheme.bodyMedium?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          )),
                          const SizedBox(height: 4),
                          Text('Tap + to add a new entry',
                              style: AppTypography.textTheme.bodySmall?.copyWith(
                                color: AppColors.outline,
                              )),
                        ],
                      ),
                    )
                  : _buildEntryList(vault.currentSlotEntries, context),
            ),
          ],
        ],
      ),
    );
  }

  /// Shown instead of the entry list when the selected tier has a daily
  /// access time window configured and the current time falls outside
  /// it -- a hard block, not a re-auth prompt: even the right PIN
  /// shouldn't open access outside the allowed window, matching the
  /// parental-control intent this policy exists for.
  Widget _buildTimeBlockedTier(BuildContext context, VaultProvider vault) {
    final tier = vault.selectedTier;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_outlined, color: AppColors.outline, size: 48),
          const SizedBox(height: 12),
          Text('${tier.label} tier is outside its access window',
              style: AppTypography.textTheme.bodyMedium?.copyWith(
                color: AppColors.onSurfaceVariant,
              ), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('Try again during the allowed time range',
              style: AppTypography.textTheme.bodySmall?.copyWith(
                color: AppColors.outline,
              )),
        ],
      ),
    );
  }

  /// Shown instead of the entry list when the selected tier has a PIN
  /// configured and isn't unlocked for this session -- deliberately
  /// replaces the whole list (not just blurring details), since entry
  /// titles/usernames are the thing being protected.
  Widget _buildLockedTier(BuildContext context, VaultProvider vault) {
    final tier = vault.selectedTier;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline, color: AppColors.outline, size: 48),
          const SizedBox(height: 12),
          Text('${tier.label} tier is locked', style: AppTypography.textTheme.bodyMedium?.copyWith(
            color: AppColors.onSurfaceVariant,
          )),
          const SizedBox(height: 4),
          Text('Enter the PIN to view these entries',
              style: AppTypography.textTheme.bodySmall?.copyWith(
                color: AppColors.outline,
              )),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.pin_outlined, size: 18),
            label: const Text('Enter PIN'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => PinGateScreen(tier: tier, onVerified: () {}),
            )),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryList(List<Entry> entries, BuildContext context) {
    final folders = entries.where((e) => e.entryKind == EntryKind.folder).toList();
    final folderIds = folders.map((f) => f.id).toSet();
    final ungrouped = entries.where((e) => !folderIds.contains(e.folderId) && e.entryKind != EntryKind.folder).toList();

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      children: [
        ...ungrouped.map((entry) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _entryCard(entry, context),
        )),
        ...folders.map((folder) {
          final children = entries.where((e) => e.folderId == folder.id && e.entryKind != EntryKind.folder).toList();
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FolderGroup(
              folderName: folder.title,
              entries: children,
              entryBuilder: (entry) => _entryCard(entry, context),
            ),
          );
        }),
      ],
    );
  }

  Widget _entryCard(Entry entry, BuildContext context) {
    return EntryCard(
      entry: EntrySummary(
        id: entry.id, tier: entry.tier, entryKind: entry.entryKind,
        title: entry.title, username: entry.username,
        url: entry.url, emoji: entry.emoji, bgColor: entry.bgColor, iconUrl: entry.iconUrl, notes: entry.notes,
        hasTotp: entry.hasTotp, tags: entry.tags, favorite: entry.favorite,
        updatedAt: entry.updatedAt,
        passwordAgeDays: entry.updatedAt > 0
            ? (DateTime.now().millisecondsSinceEpoch ~/ 1000 - entry.updatedAt) ~/ 86400 : 0,
        breachStatus: entry.breachStatus,
        customFieldCount: entry.customFields.length,
        attachmentCount: entry.attachments.length,
      ),
      onTap: () => Navigator.pushNamed(context, '/vault/detail', arguments: entry.id),
    );
  }

  void _showVaultSwitcher(BuildContext context, String currentId) async {
    final vault = context.read<VaultProvider>();
    final registry = await vault.loadVaultRegistry();
    if (!context.mounted) return;

    await showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('VAULTS', style: AppTypography.textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
              )),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: Column(
                  children: registry.vaults.map((meta) {
                    final active = meta.vaultId == currentId;
                    return Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: Material(
                        color: active ? AppColors.copperSecurity.withValues(alpha: 0.2) : AppColors.charcoalSoft,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: active ? null : () {
                            // Switching needs that vault's own password —
                            // no shortcut here, same security boundary as
                            // every other vault. The full Vaults screen
                            // already has the proper unlock dialog; this
                            // quick switcher hands off to it rather than
                            // duplicating that flow.
                            Navigator.pop(ctx);
                            Navigator.pushNamed(context, AppRoute.familyVaults.path);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Row(
                              children: [
                                Icon(
                                  active ? Icons.folder : Icons.folder_outlined,
                                  color: active ? AppColors.copperSecurity : AppColors.onSurfaceVariant,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    meta.name,
                                    style: AppTypography.textTheme.bodyMedium?.copyWith(
                                      fontWeight: active ? FontWeight.bold : FontWeight.normal,
                                      color: active ? AppColors.copperSecurity : AppColors.onSurface,
                                    ),
                                  ),
                                ),
                                if (active)
                                  const Icon(Icons.check, color: AppColors.copperSecurity, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickEntryType(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('NEW ENTRY', style: AppTypography.textTheme.labelSmall?.copyWith(
                color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
              )),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.9,
                children: EntryKind.values.map((k) => Material(
                  color: AppColors.charcoalSoft,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.pushNamed(context, '/vault/add', arguments: k);
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_icon(k), color: AppColors.copperSecurity, size: 28),
                        const SizedBox(height: 6),
                        Text(k.label, style: AppTypography.textTheme.labelSmall?.copyWith(
                          color: AppColors.onSurface, fontSize: 10,
                        ), textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                )).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _icon(EntryKind k) => switch (k) {
    EntryKind.login => Icons.vpn_key_outlined,
    EntryKind.creditCard => Icons.credit_card_outlined,
    EntryKind.identity => Icons.badge_outlined,
    EntryKind.sshKey => Icons.terminal_outlined,
    EntryKind.secureNote => Icons.note_outlined,
    EntryKind.folder => Icons.folder_outlined,
  };
}

class _TierTab extends StatelessWidget {
  final String label;
  final Tier tier;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _TierTab({required this.label, required this.tier, required this.selected, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.15) : AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? color : AppColors.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 10, height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: AppTypography.textTheme.labelSmall?.copyWith(
                  color: selected ? color : AppColors.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
