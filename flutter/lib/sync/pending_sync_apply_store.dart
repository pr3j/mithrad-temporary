import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'queue_item.dart';

/// Admin-approved queue items that arrived while this device's vault
/// wasn't unlocked, so applying them had to be deferred rather than
/// lost -- see SyncService._pendingApplies/retryPendingApplies, which
/// this store backs. A twin of PendingQueueStore (same directory
/// pattern, same reasoning: this file holds no vault secrets, since
/// QueueItem payloads are already encrypted -- under the vault master
/// key here, see queue_item.dart's decryptPayload -- so it's safe to
/// keep as plain JSON without needing the master key, which matters
/// specifically because these items are queued PRECISELY because that
/// key isn't available yet).
///
/// Deliberately NOT scoped per-vault, matching PendingQueueStore's own
/// existing precedent rather than introducing a new, inconsistent
/// convention: SyncService already holds a single VaultProvider
/// reference at a time (see bindVault), so the sync subsystem as a
/// whole doesn't currently support concurrent multi-vault sync sessions
/// to begin with -- adding vault-scoping only here would be
/// over-engineering relative to that existing assumption, not fixing
/// anything real.
class PendingSyncApplyStore {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    final syncDir = Directory('${dir.path}/sync');
    if (!await syncDir.exists()) await syncDir.create(recursive: true);
    return File('${syncDir.path}/pending_sync_applies.json');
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

  /// Overwrites the persisted list with exactly `items` -- callers pass
  /// the full current in-memory list each time (matching Rust's
  /// persist_pending_sync), not an incremental add/remove, since the
  /// caller (SyncService) already holds the authoritative in-memory
  /// list and this store is just a mirror of it.
  static Future<void> saveAll(List<QueueItem> items) async {
    final file = await _file();
    if (items.isEmpty) {
      // No stale file left around for something no longer pending --
      // matches Rust's persist_pending_sync doing the same.
      if (await file.exists()) await file.delete();
      return;
    }
    await file.writeAsString(jsonEncode(items.map((i) => i.toJson()).toList()));
  }
}
