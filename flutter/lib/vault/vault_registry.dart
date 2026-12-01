import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Family Mode: lets the app manage multiple independent named vault
/// files (e.g. "Dad", "Mom", "Kids Tablet"). Ported from the desktop
/// app's vault_registry.rs — same design, same security boundary.
///
/// IMPORTANT SECURITY BOUNDARY: each named vault is a completely
/// independent, separately-encrypted vault with its own master password,
/// its own duress config, its own everything. This registry is purely an
/// index — display name, vault id, a UI color, and a COSMETIC "admin"
/// flag for the picker screen (a crown badge, nothing more). It contains
/// zero secrets and grants zero technical access. Marking someone "admin"
/// here does NOT let them open another family member's vault — there is
/// no backdoor. The actual security boundary between family members is
/// the same AES-256-GCM/PBKDF2 protection every vault already has.
///
/// (Not to be confused with the sync feature's admin keypair — see
/// lib/sync/admin_identity.dart — which IS a real cryptographic authority
/// for approving queued changes. Same word, two unrelated meanings.)
///
/// The registry file is plain JSON, intentionally readable before any
/// vault is unlocked — the picker needs to show names before the person
/// authenticates to anything.
class VaultMeta {
  final String name;
  final String vaultId; // bare id — VaultProvider maps this to vault_<id>.vault.json
  final String color;
  final int createdAt;
  final bool isAdmin; // cosmetic only — see class doc comment

  const VaultMeta({
    required this.name,
    required this.vaultId,
    required this.color,
    required this.createdAt,
    required this.isAdmin,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'vault_id': vaultId,
        'color': color,
        'created_at': createdAt,
        'is_admin': isAdmin,
      };

  factory VaultMeta.fromJson(Map<String, dynamic> json) => VaultMeta(
        name: json['name'] as String,
        vaultId: json['vault_id'] as String,
        color: json['color'] as String? ?? '#d4b26a',
        createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
        isAdmin: json['is_admin'] as bool? ?? false,
      );
}

class VaultRegistry {
  static const _registryFile = 'vaults_registry.json';

  List<VaultMeta> vaults;
  VaultRegistry({List<VaultMeta>? vaults}) : vaults = vaults ?? [];

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/vaults/$_registryFile');
  }

  static Future<VaultRegistry> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return VaultRegistry();
      final list = jsonDecode(await file.readAsString()) as List<dynamic>;
      return VaultRegistry(vaults: list.map((e) => VaultMeta.fromJson(e as Map<String, dynamic>)).toList());
    } catch (_) {
      return VaultRegistry();
    }
  }

  Future<void> save() async {
    final file = await _file();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(vaults.map((v) => v.toJson()).toList()));
  }

  /// Turn a display name into a filesystem-safe, lowercase, hyphenated
  /// filename stem (e.g. "Dad's Tablet!" → "dads-tablet").
  static String _slugify(String name) {
    final raw = name.split('').map((c) {
      final isAlnum = RegExp(r'[a-zA-Z0-9]').hasMatch(c);
      return isAlnum ? c.toLowerCase() : '-';
    }).join();
    final trimmed = raw.split('-').where((s) => s.isNotEmpty).join('-');
    return trimmed.isEmpty ? 'vault' : trimmed;
  }

  /// Registers a new vault entry with a unique id, WITHOUT creating the
  /// actual vault file — that happens separately via
  /// VaultProvider.createVault(vaultId: ...) once the caller has a
  /// password for it.
  VaultMeta add(String name, String color, {bool isAdmin = false}) {
    final base = _slugify(name);
    var slug = base;
    var n = 1;
    while (vaults.any((v) => v.vaultId == slug)) {
      n++;
      slug = '$base-$n';
    }
    final meta = VaultMeta(
      name: name,
      vaultId: slug,
      color: color,
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      isAdmin: isAdmin,
    );
    vaults.add(meta);
    return meta;
  }

  void remove(String vaultId) {
    vaults.removeWhere((v) => v.vaultId == vaultId);
  }

  bool rename(String vaultId, String newName) {
    final idx = vaults.indexWhere((v) => v.vaultId == vaultId);
    if (idx == -1) return false;
    vaults[idx] = VaultMeta(
      name: newName,
      vaultId: vaults[idx].vaultId,
      color: vaults[idx].color,
      createdAt: vaults[idx].createdAt,
      isAdmin: vaults[idx].isAdmin,
    );
    return true;
  }

  /// Backward-compat: if the default vault file exists on disk but isn't
  /// tracked in the registry yet (someone upgrading from before Family
  /// Mode existed), register it automatically as "My Vault" so it shows
  /// up without any data loss or action required.
  Future<bool> ensureDefaultRegistered() async {
    final dir = await getApplicationDocumentsDirectory();
    final defaultPath = File('${dir.path}/vaults/default.vault.json');
    if (await defaultPath.exists() && !vaults.any((v) => v.vaultId == 'default')) {
      vaults.insert(0, VaultMeta(
        name: 'My Vault',
        vaultId: 'default',
        color: '#d4b26a',
        createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        isAdmin: true,
      ));
      return true;
    }
    return false;
  }
}
