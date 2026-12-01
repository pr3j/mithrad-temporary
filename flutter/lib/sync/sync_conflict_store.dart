import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'queue_item.dart';

/// Approved sync Update items whose target entry had moved (a different
/// updatedAt than the proposing device expected) at apply time -- see
/// VaultProvider.tryApplyQueueItem's SyncApplyOutcome.conflict and
/// SyncService.recordSyncConflict, which this store backs. NOT retried
/// automatically the way PendingSyncApplyStore's items are -- waiting
/// doesn't resolve a real divergence between two devices' edits the way
/// it resolves "vault was locked." Sits here until a human picks a side
/// via SyncService.resolveSyncConflict. A twin of PendingSyncApplyStore
/// in every other respect -- same directory pattern, same "payload's
/// already encrypted, safe to store plainly" reasoning, same
/// deliberately-unscoped-per-vault choice (see that file's doc comment
/// for why).
class SyncConflictStore {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    final syncDir = Directory('${dir.path}/sync');
    if (!await syncDir.exists()) await syncDir.create(recursive: true);
    return File('${syncDir.path}/sync_conflicts.json');
  }

  static Future<List<QueueItem>> loadAll() async {
    final file = await _file();
    if (!await file.exists()) return [];
    try {
      final list = jsonDecode(await file.readAsString()) as List<dynamic>;
      return list.map((e) => QueueItem.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Overwrites the persisted list with exactly `items` -- same
  /// whole-list-mirror contract as PendingSyncApplyStore.saveAll.
  static Future<void> saveAll(List<QueueItem> items) async {
    final file = await _file();
    if (items.isEmpty) {
      if (await file.exists()) await file.delete();
      return;
    }
    await file.writeAsString(jsonEncode(items.map((i) => i.toJson()).toList()));
  }
}
