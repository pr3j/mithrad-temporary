import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'queue_item.dart';

/// Items pushed to the admin device, awaiting a human decision. Separate
/// from the vault itself — these are pending changes, not yet real
/// entries, and this file holds no vault secrets since QueueItem payloads
/// are already encrypted under the vault master key (see queue_item.dart).
class PendingQueueStore {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    final syncDir = Directory('${dir.path}/sync');
    if (!await syncDir.exists()) await syncDir.create(recursive: true);
    return File('${syncDir.path}/pending_queue.json');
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

  static Future<void> add(QueueItem item) async {
    final all = await loadAll();
    all.removeWhere((i) => i.id == item.id);
    all.add(item);
    await _saveAll(all);
  }

  static Future<void> remove(String itemId) async {
    final all = await loadAll();
    all.removeWhere((i) => i.id == itemId);
    await _saveAll(all);
  }

  static Future<void> _saveAll(List<QueueItem> items) async {
    final file = await _file();
    await file.writeAsString(jsonEncode(items.map((i) => i.toJson()).toList()));
  }
}
