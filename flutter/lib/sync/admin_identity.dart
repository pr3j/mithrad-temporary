import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import '../crypto/crypto_service_provider.dart';
import 'ed25519_signer.dart';

/// The admin signing keypair — deliberately separate from both the vault
/// master key and the per-device identity key, and protected by its own
/// passphrase (your call: a second credential, but an unforgeable one).
/// Only the device(s) designated as admin ever hold this; every other
/// paired device only ever sees the admin's PUBLIC key, learned once at
/// pairing time, and uses it to verify — never to sign.
class AdminIdentity {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    final syncDir = Directory('${dir.path}/sync');
    if (!await syncDir.exists()) await syncDir.create(recursive: true);
    return File('${syncDir.path}/admin_identity.enc');
  }

  static Future<bool> existsOnThisDevice() async => (await _file()).exists();

  /// Generates a new admin keypair, encrypts its seed under [passphrase],
  /// and persists it. Returns the keypair so the caller can register this
  /// device's public key with [TrustedDeviceStore] and share it via the
  /// pairing QR code. The passphrase itself is never stored — same
  /// discipline as the vault master password.
  static Future<Ed25519KeyPair> generateAndSave(String passphrase) async {
    final kp = await Ed25519KeyPair.generate();
    final seed = await kp.extractSeed();

    final crypto = CryptoServiceProvider.instance;
    final salt = crypto.generateSalt(length: 32);
    final key = await crypto.deriveKey(password: passphrase, salt: salt);
    final enc = await crypto.encrypt(key: key, plaintext: seed);

    final w = BytesBuilder();
    _writeBlock(w, salt);
    _writeBlock(w, enc['nonce']!);
    _writeBlock(w, enc['ciphertext']!);

    await (await _file()).writeAsBytes(w.toBytes(), flush: true);
    return kp;
  }

  /// Attempts to unlock the admin keypair with [passphrase]. Returns null
  /// on a wrong passphrase or missing file — never throws, never partially
  /// succeeds, same contract as VaultProvider.unlock.
  static Future<Ed25519KeyPair?> unlock(String passphrase) async {
    final file = await _file();
    if (!await file.exists()) return null;
    try {
      final bytes = await file.readAsBytes();
      final blocks = _readBlocks(bytes, count: 3);
      if (blocks == null) return null;
      final [salt, nonce, ciphertext] = blocks;

      final crypto = CryptoServiceProvider.instance;
      final key = await crypto.deriveKey(password: passphrase, salt: salt);
      final seed = await crypto.decrypt(key: key, nonce: nonce, ciphertext: ciphertext);
      return Ed25519KeyPair.fromSeed(seed);
    } catch (_) {
      return null;
    }
  }

  static void _writeBlock(BytesBuilder w, List<int> data) {
    final len = data.length;
    w.addByte((len >> 24) & 0xFF);
    w.addByte((len >> 16) & 0xFF);
    w.addByte((len >> 8) & 0xFF);
    w.addByte(len & 0xFF);
    w.add(data);
  }

  static List<List<int>>? _readBlocks(List<int> data, {required int count}) {
    final out = <List<int>>[];
    var o = 0;
    for (var i = 0; i < count; i++) {
      if (data.length < o + 4) return null;
      final len = (data[o] << 24) | (data[o + 1] << 16) | (data[o + 2] << 8) | data[o + 3];
      o += 4;
      if (data.length < o + len) return null;
      out.add(data.sublist(o, o + len));
      o += len;
    }
    return out;
  }
}
