import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../sync/sync_service.dart';
import '../../vault/models/entry.dart';
import '../../vault/providers/vault_provider.dart';

/// Reviews sync-Update conflicts flagged by VaultProvider.
/// tryApplyQueueItem's SyncApplyOutcome.conflict: an approved update
/// whose target entry had moved (a different updatedAt) since the
/// proposing device snapshotted it, so it was deliberately NOT applied
/// -- a human picks a side here instead of either device silently
/// overwriting the other.
class SyncConflictsScreen extends StatefulWidget {
  const SyncConflictsScreen({super.key});

  @override
  State<SyncConflictsScreen> createState() => _SyncConflictsScreenState();
}

class _SyncConflictsScreenState extends State<SyncConflictsScreen> {
  List<SyncConflictSummary> _conflicts = [];
  bool _loading = true;
  String? _busyItemId;
  final Set<String> _revealed = {};

  @override
  void initState() {
    super.initState();
    SyncService.instance.bindVault(context.read<VaultProvider>());
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final conflicts = await SyncService.instance.listSyncConflicts();
    if (!mounted) return;
    setState(() { _conflicts = conflicts; _loading = false; });
  }

  Future<void> _resolve(SyncConflictSummary c, {required bool keepIncoming}) async {
    setState(() => _busyItemId = c.itemId);
    final ok = await SyncService.instance.resolveSyncConflict(c.itemId, keepIncoming: keepIncoming);
    if (!mounted) return;
    setState(() => _busyItemId = null);
    if (ok) {
      _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not resolve -- vault may not be unlocked.')),
      );
    }
  }

  String _passwordOf(Entry e) => String.fromCharCodes(e.password.ciphertext);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Sync Conflicts', style: AppTypography.textTheme.displaySmall)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _conflicts.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline, color: AppColors.outline, size: 48),
                      const SizedBox(height: 12),
                      Text('No unresolved conflicts right now', style: AppTypography.textTheme.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(24),
                    itemCount: _conflicts.length + 1,
                    itemBuilder: (ctx, i) {
                      if (i == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            "These are approved edits from paired devices that couldn't be applied automatically "
                            "because this device's copy had already changed since the edit was proposed. Pick which "
                            "version to keep -- the other is discarded.",
                            style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant),
                          ),
                        );
                      }
                      final c = _conflicts[i - 1];
                      final busy = _busyItemId == c.itemId;
                      final revealed = _revealed.contains(c.itemId);
                      final displayTitle = c.local?.title ?? c.incoming.title;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: MithradCard(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.warning_amber_rounded, color: AppColors.copperSecurity, size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(displayTitle, style: AppTypography.textTheme.bodyMedium,
                                        overflow: TextOverflow.ellipsis)),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                if (c.local == null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      "This entry no longer exists on this device -- only \"Discard incoming\" is available.",
                                      style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.error),
                                    ),
                                  ),
                                Table(
                                  columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth(), 2: FlexColumnWidth()},
                                  children: [
                                    TableRow(children: [
                                      const SizedBox(),
                                      Text('This device', style: AppTypography.textTheme.labelSmall?.copyWith(
                                          color: AppColors.onSurfaceVariant, fontWeight: FontWeight.w600)),
                                      Text('Incoming', style: AppTypography.textTheme.labelSmall?.copyWith(
                                          color: AppColors.onSurfaceVariant, fontWeight: FontWeight.w600)),
                                    ]),
                                    _fieldRow('Title', c.local?.title, c.incoming.title),
                                    _fieldRow('Username', c.local?.username, c.incoming.username),
                                    _fieldRow(
                                      'Password',
                                      c.local == null ? null : (revealed ? _passwordOf(c.local!) : '••••••••'),
                                      revealed ? _passwordOf(c.incoming) : '••••••••',
                                    ),
                                    _fieldRow('URL', c.local?.url, c.incoming.url),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                TextButton.icon(
                                  onPressed: () => setState(() {
                                    if (revealed) { _revealed.remove(c.itemId); } else { _revealed.add(c.itemId); }
                                  }),
                                  icon: Icon(revealed ? Icons.visibility_off : Icons.visibility, size: 16),
                                  label: Text(revealed ? 'Hide password' : 'Show password'),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    if (c.local != null) ...[
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: busy ? null : () => _resolve(c, keepIncoming: false),
                                          child: const Text("Keep this device's version"),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: busy ? null : () => _resolve(c, keepIncoming: true),
                                        child: busy
                                            ? const SizedBox(width: 16, height: 16,
                                                child: CircularProgressIndicator(strokeWidth: 2))
                                            : Text(c.local != null ? 'Keep incoming version' : 'Discard incoming'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  TableRow _fieldRow(String label, String? local, String incoming) {
    final changed = local != incoming;
    return TableRow(children: [
      Padding(
        padding: const EdgeInsets.only(top: 4, right: 8),
        child: Text(label, style: AppTypography.textTheme.labelSmall?.copyWith(color: AppColors.onSurfaceVariant)),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4, right: 8),
        child: Text(
          local == null ? '—' : (local.isEmpty ? '(empty)' : local),
          style: AppTypography.textTheme.labelSmall?.copyWith(
              color: changed ? AppColors.onSurface : AppColors.onSurfaceVariant),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          incoming.isEmpty ? '(empty)' : incoming,
          style: AppTypography.textTheme.labelSmall?.copyWith(
              color: changed ? AppColors.copperSecurity : AppColors.onSurfaceVariant),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ]);
  }
}
