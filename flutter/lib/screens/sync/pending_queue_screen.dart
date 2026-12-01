import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../sync/pending_queue_store.dart';
import '../../sync/queue_item.dart';
import '../../sync/sync_service.dart';
import '../../vault/models/entry.dart';
import '../../vault/providers/vault_provider.dart';

/// Admin-only: shows every change pushed by another paired device that's
/// waiting for a decision. Approving signs it with the admin key (see
/// SyncService.approveQueueItem) and broadcasts that signature to every
/// other reachable trusted device -- that signature, not this screen's
/// UI, is what every device actually checks before applying anything.
class PendingQueueScreen extends StatefulWidget {
  const PendingQueueScreen({super.key});

  @override
  State<PendingQueueScreen> createState() => _PendingQueueScreenState();
}

class _PendingQueueScreenState extends State<PendingQueueScreen> {
  List<QueueItem> _items = [];
  final Map<String, String> _previews = {};
  bool _loading = true;
  String? _busyItemId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await SyncService.instance.loadPendingQueue();
    final vault = context.read<VaultProvider>();
    for (final item in items) {
      if (item.operation == QueueOperation.delete) continue;
      final json = await vault.previewQueueItem(item);
      if (json != null) _previews[item.id] = json;
    }
    if (!mounted) return;
    setState(() { _items = items; _loading = false; });
  }

  Future<void> _approve(QueueItem item) async {
    setState(() => _busyItemId = item.id);
    final ok = await SyncService.instance.approveQueueItem(item);
    if (!mounted) return;
    setState(() => _busyItemId = null);
    if (ok) {
      _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not approve -- vault may not be unlocked.')),
      );
    }
  }

  Future<void> _reject(QueueItem item) async {
    setState(() => _busyItemId = item.id);
    await PendingQueueStore.remove(item.id);
    if (!mounted) return;
    setState(() => _busyItemId = null);
    _load();
  }

  String _describe(QueueItem item) {
    switch (item.operation) {
      case QueueOperation.delete:
        return 'Delete an entry';
      case QueueOperation.create:
      case QueueOperation.update:
        final json = _previews[item.id];
        if (json == null) return item.operation == QueueOperation.create ? 'New entry' : 'Updated entry';
        try {
          final entry = Entry.fromJson(jsonDecode(json) as Map<String, dynamic>);
          final verb = item.operation == QueueOperation.create ? 'New entry' : 'Update to';
          return '$verb: ${entry.title}${entry.username.isNotEmpty ? " (${entry.username})" : ""}';
        } catch (_) {
          return item.operation == QueueOperation.create ? 'New entry' : 'Updated entry';
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Pending Changes', style: AppTypography.textTheme.displaySmall)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline, color: AppColors.outline, size: 48),
                      const SizedBox(height: 12),
                      Text('Nothing pending', style: AppTypography.textTheme.bodyMedium?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      )),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(24),
                    itemCount: _items.length,
                    itemBuilder: (ctx, i) {
                      final item = _items[i];
                      final busy = _busyItemId == item.id;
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
                                    Icon(
                                      item.operation == QueueOperation.delete
                                          ? Icons.delete_outline
                                          : item.operation == QueueOperation.create
                                              ? Icons.add_circle_outline
                                              : Icons.edit_outlined,
                                      color: AppColors.copperSecurity, size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(_describe(item), style: AppTypography.textTheme.bodyMedium)),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('From device ${item.originDeviceId.substring(0, 8)}…',
                                    style: AppTypography.textTheme.labelSmall?.copyWith(
                                      color: AppColors.onSurfaceVariant,
                                    )),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: busy ? null : () => _reject(item),
                                        child: const Text('Reject'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: busy ? null : () => _approve(item),
                                        child: busy
                                            ? const SizedBox(width: 16, height: 16,
                                                child: CircularProgressIndicator(strokeWidth: 2))
                                            : const Text('Approve'),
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
}
