import 'dart:convert';
import 'dart:math';
import '../crypto/crypto_service_provider.dart';
import 'shamir.dart';

/// Emergency (Shamir) recovery — ported from the desktop app's
/// EmergencyBlob (auth_chain.rs), same design:
///
/// A random 32-byte "recovery key" (NOT the master key, and NOT derived
/// from any password) is generated. That recovery key is what actually
/// gets Shamir-split into shares — never the master key directly, so
/// reconfiguring share count later doesn't require re-deriving anything
/// tied to the vault's real protection. The recovery key also encrypts a
/// stored copy of the real master key. A salted hash of the recovery key
/// lets reconstruction be VERIFIED correct before ever attempting to
/// decrypt anything — this is what makes ShamirSecretSharing.combine's
/// "wrong shares silently produce wrong bytes" behavior safe to build on.
///
/// Lives in the vault file's clear header (see vault_format.dart) — has
/// to be readable before the master password is known, since recovery
/// exists specifically for when that password is lost.
class EmergencyBlob {
  final List<int> encMasterKeyNonce;
  final List<int> encMasterKeyCiphertext;
  final String recoveryKeyHash; // hex
  final List<int> recoveryKeySalt;
  final int threshold;
  final int total;

  const EmergencyBlob({
    required this.encMasterKeyNonce,
    required this.encMasterKeyCiphertext,
    required this.recoveryKeyHash,
    required this.recoveryKeySalt,
    required this.threshold,
    required this.total,
  });

  /// Sets up emergency recovery for [masterKey]. Returns the blob (to be
  /// stored in the vault's clear header) and the share strings — shown to
  /// the user exactly once, never persisted anywhere by this app.
  static Future<({EmergencyBlob blob, List<String> shares})> create({
    required List<int> masterKey,
    required int threshold,
    required int total,
  }) async {
    final rng = Random.secure();
    final recoveryKey = List<int>.generate(32, (_) => rng.nextInt(256));

    final shares = ShamirSecretSharing.split(recoveryKey, threshold: threshold, total: total);

    final crypto = CryptoServiceProvider.instance;
    final enc = await crypto.encrypt(key: recoveryKey, plaintext: masterKey);

    final salt = List<int>.generate(32, (_) => rng.nextInt(256));
    final hash = await _hashRecoveryKey(recoveryKey, salt);

    return (
      blob: EmergencyBlob(
        encMasterKeyNonce: enc['nonce']!,
        encMasterKeyCiphertext: enc['ciphertext']!,
        recoveryKeyHash: hash,
        recoveryKeySalt: salt,
        threshold: threshold,
        total: total,
      ),
      shares: shares.map((s) => s.toBase64()).toList(),
    );
  }

  /// Reconstructs the real master key from [shareStrings], or returns
  /// null if there aren't enough correct shares. The salted-hash check
  /// happens BEFORE any attempt to decrypt anything — a wrong/insufficient
  /// set of shares is rejected here, not discovered as garbled vault data.
  Future<List<int>?> verifyAndRecover(List<String> shareStrings) async {
    try {
      final shares = shareStrings.map(ShamirShare.fromBase64).whereType<ShamirShare>().toList();
      if (shares.length < threshold) return null;

      final recoveredKey = ShamirSecretSharing.combine(shares);
      if (recoveredKey.length != 32) return null;

      final computedHash = await _hashRecoveryKey(recoveredKey, recoveryKeySalt);
      if (!_constantTimeEquals(computedHash, recoveryKeyHash)) return null;

      final crypto = CryptoServiceProvider.instance;
      final masterKey = await crypto.decrypt(
        key: recoveredKey,
        nonce: encMasterKeyNonce,
        ciphertext: encMasterKeyCiphertext,
      );
      if (masterKey.length != 32) return null;
      return masterKey;
    } catch (_) {
      return null;
    }
  }

  static Future<String> _hashRecoveryKey(List<int> recoveryKey, List<int> salt) async {
    final crypto = CryptoServiceProvider.instance;
    final hash = await crypto.sha256([...salt, ...recoveryKey]);
    return hash.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  Map<String, dynamic> toJson() => {
        'enc_master_key_nonce': base64Encode(encMasterKeyNonce),
        'enc_master_key_ciphertext': base64Encode(encMasterKeyCiphertext),
        'recovery_key_hash': recoveryKeyHash,
        'recovery_key_salt': base64Encode(recoveryKeySalt),
        'threshold': threshold,
        'total': total,
      };

  factory EmergencyBlob.fromJson(Map<String, dynamic> json) => EmergencyBlob(
        encMasterKeyNonce: base64Decode(json['enc_master_key_nonce'] as String),
        encMasterKeyCiphertext: base64Decode(json['enc_master_key_ciphertext'] as String),
        recoveryKeyHash: json['recovery_key_hash'] as String,
        recoveryKeySalt: base64Decode(json['recovery_key_salt'] as String),
        threshold: json['threshold'] as int,
        total: json['total'] as int,
      );
}
