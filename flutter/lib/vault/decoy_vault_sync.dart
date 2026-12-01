import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import '../crypto/crypto_service_provider.dart';
import 'models/entry.dart';

/// The decoy vault deliberately lives OUTSIDE the real vault's encryption.
/// It has to: the duress trigger must work on `[anything][suffix]`, even
/// when the "anything" is nothing like the real password — which means at
/// the moment of triggering, there is no real master key available to
/// decrypt anything. So the entries the person tagged isDecoy get kept in
/// a small separate file, encrypted with a key derived from the suffix
/// itself (plus the duress salt already sitting in the main vault's clear
/// header — see vault_format.dart). Anyone who knows the suffix can open
/// this file; that's not a weakness, it's the whole point — the person
/// under duress needs it to open just as reliably as an attacker forcing
/// them to type it would.
class DecoyVaultSync {
  static Future<File> _file({String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final dir = await getApplicationDocumentsDirectory();
    final name = id == null ? 'default.decoy.dat' : 'vault_$id.decoy.dat';
    return File('${dir.path}/vaults/$name');
  }

  /// Same derivation used at write time and at read time — domain-
  /// separated from the suffix's own verification hash (see
  /// vault_format's matchesDuressSuffix) so this key is never reused for
  /// anything else. Deliberately depends only on the duress salt (already
  /// sitting in the vault file's clear header) and NOT on the suffix text
  /// itself — the decoy store needs to be readable from the plain
  /// wrong-password path too (hidden behind the panic gesture, not behind
  /// knowing the suffix), not just from an exact duress-suffix match.
  static Future<List<int>> deriveDecoyKey({required List<int> duressSalt}) {
    final crypto = CryptoServiceProvider.instance;
    return crypto.sha256(<int>[
      ...utf8.encode('mithrad-decoy-key:'),
      ...duressSalt,
    ]);
  }

  /// Call this every time the real vault saves. Pulls every isDecoy entry
  /// out of [slots], re-encrypts just those under the duress-salt-derived
  /// key, and writes them to the separate decoy file. No-op if no duress
  /// setup is configured — there's nothing to keep in sync with.
  static Future<void> syncFromRealVault({
    required List<List<Entry>> slots,
    required List<int> duressSalt,
    String? vaultId,
  }) async {
    final decoyEntries = <Entry>[
      for (final slot in slots) for (final e in slot) if (e.isDecoy) e,
    ];

    final crypto = CryptoServiceProvider.instance;
    final key = await deriveDecoyKey(duressSalt: duressSalt);
    final json = jsonEncode({
      'entries': decoyEntries.map((e) => e.toJson()).toList(),
      'synced_at': DateTime.now().toIso8601String(),
    });
    final enc = await crypto.encrypt(key: key, plaintext: utf8.encode(json));

    final w = BytesBuilder();
    w.add(utf8.encode('MDCY'));
    w.addByte(enc['nonce']!.length & 0xFF);
    w.add(enc['nonce']!);
    final len = enc['ciphertext']!.length;
    w.addByte((len >> 24) & 0xFF);
    w.addByte((len >> 16) & 0xFF);
    w.addByte((len >> 8) & 0xFF);
    w.addByte(len & 0xFF);
    w.add(enc['ciphertext']!);

    final file = await _file(vaultId: vaultId);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(w.toBytes(), flush: true);
  }

  /// Reads back whatever decoy entries were last synced. Only needs the
  /// duress salt — readable straight from the vault file's clear header —
  /// so this works both from a confirmed duress-suffix match AND from the
  /// plain wrong-password path (gated by the panic gesture instead).
  /// Returns an empty list — never throws — if nothing was ever synced.
  static Future<List<Entry>> loadDecoyEntries({
    required List<int> duressSalt,
    String? vaultId,
  }) async {
    try {
      final file = await _file(vaultId: vaultId);
      if (!await file.exists()) return [];
      final data = await file.readAsBytes();
      if (data.length < 9 || utf8.decode(data.sublist(0, 4)) != 'MDCY') return [];
      var o = 4;
      final nonceLen = data[o]; o += 1;
      if (data.length < o + nonceLen + 4) return [];
      final nonce = data.sublist(o, o + nonceLen); o += nonceLen;
      final len = (data[o] << 24) | (data[o + 1] << 16) | (data[o + 2] << 8) | data[o + 3];
      o += 4;
      if (data.length < o + len) return [];
      final ciphertext = data.sublist(o, o + len);

      final crypto = CryptoServiceProvider.instance;
      final key = await deriveDecoyKey(duressSalt: duressSalt);
      final plaintext = await crypto.decrypt(key: key, nonce: nonce, ciphertext: ciphertext);
      final json = jsonDecode(utf8.decode(plaintext)) as Map<String, dynamic>;
      return (json['entries'] as List<dynamic>)
          .map((e) => Entry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
