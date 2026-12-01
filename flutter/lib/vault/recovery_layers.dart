import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:path_provider/path_provider.dart';
import '../crypto/crypto_service_provider.dart';
import 'shamir.dart';

enum RecoveryLayerType { question, password, pattern }

/// One "forgot password" layer — a question/alternate-password/pattern
/// prompt the person set up in advance. Each layer gates exactly one
/// Shamir share of the SAME recovery key EmergencyBlob uses (see that
/// file for the full split/verify design) — encrypted under a key
/// derived from that layer's own answer via the slow PBKDF2 path (an
/// answer is human-guessable, unlike a random Shamir share string, so it
/// needs the same offline-guessing resistance the master password gets).
///
/// Answering [threshold] layers correctly recovers [threshold] shares,
/// which combine exactly like emergency recovery does. Answering fewer
/// just fails to decrypt those specific shares (AEAD auth rejects a
/// wrong answer's derived key) — there's no separate "is this answer
/// right" check to leak partial information from.
class RecoveryLayer {
  final String id;
  final RecoveryLayerType type;
  final String prompt;
  final List<int> answerSalt;
  final List<int> shareNonce;
  final List<int> encryptedShare;

  const RecoveryLayer({
    required this.id,
    required this.type,
    required this.prompt,
    required this.answerSalt,
    required this.shareNonce,
    required this.encryptedShare,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'prompt': prompt,
        'answer_salt': base64Encode(answerSalt),
        'share_nonce': base64Encode(shareNonce),
        'encrypted_share': base64Encode(encryptedShare),
      };

  factory RecoveryLayer.fromJson(Map<String, dynamic> json) => RecoveryLayer(
        id: json['id'] as String,
        type: RecoveryLayerType.values.byName(json['type'] as String),
        prompt: json['prompt'] as String,
        answerSalt: base64Decode(json['answer_salt'] as String),
        shareNonce: base64Decode(json['share_nonce'] as String),
        encryptedShare: base64Decode(json['encrypted_share'] as String),
      );

  /// Attempts to recover this layer's share from a typed [answer].
  /// Returns null on a wrong answer — never throws, never distinguishes
  /// "wrong answer" from "corrupted data" to the caller.
  Future<ShamirShare?> tryRecoverShare(String answer) async {
    try {
      final crypto = CryptoServiceProvider.instance;
      final key = await crypto.deriveKey(password: _normalize(answer), salt: answerSalt);
      final plaintext = await crypto.decrypt(key: key, nonce: shareNonce, ciphertext: encryptedShare);
      return ShamirShare.fromBase64(utf8.decode(plaintext));
    } catch (_) {
      return null;
    }
  }

  static String _normalize(String answer) => answer.trim().toLowerCase();
}

/// The full set of configured layers + the same recovery-key verification
/// hash EmergencyBlob uses, so a caller can confirm enough correct
/// answers were given before attempting to decrypt the vault body.
class RecoveryLayerBlob {
  final List<RecoveryLayer> layers;
  final int threshold;
  final String recoveryKeyHash;
  final List<int> recoveryKeySalt;
  final List<int> encMasterKeyNonce;
  final List<int> encMasterKeyCiphertext;

  const RecoveryLayerBlob({
    required this.layers,
    required this.threshold,
    required this.recoveryKeyHash,
    required this.recoveryKeySalt,
    required this.encMasterKeyNonce,
    required this.encMasterKeyCiphertext,
  });

  static Future<RecoveryLayerBlob> create({
    required List<int> masterKey,
    required List<({RecoveryLayerType type, String prompt, String answer})> layerInputs,
    required int threshold,
  }) async {
    if (threshold < 1 || threshold > layerInputs.length) {
      throw ArgumentError('threshold must be between 1 and the number of layers');
    }
    final rng = Random.secure();
    final recoveryKey = List<int>.generate(32, (_) => rng.nextInt(256));
    final shares = ShamirSecretSharing.split(recoveryKey, threshold: threshold, total: layerInputs.length);

    final crypto = CryptoServiceProvider.instance;
    final layers = <RecoveryLayer>[];
    for (var i = 0; i < layerInputs.length; i++) {
      final input = layerInputs[i];
      final salt = crypto.generateSalt(length: 32);
      final key = await crypto.deriveKey(password: RecoveryLayer._normalize(input.answer), salt: salt);
      final shareBytes = utf8.encode(shares[i].toBase64());
      final enc = await crypto.encrypt(key: key, plaintext: shareBytes);
      layers.add(RecoveryLayer(
        id: '${DateTime.now().microsecondsSinceEpoch}-$i',
        type: input.type,
        prompt: input.prompt,
        answerSalt: salt,
        shareNonce: enc['nonce']!,
        encryptedShare: enc['ciphertext']!,
      ));
    }

    final masterKeyEnc = await crypto.encrypt(key: recoveryKey, plaintext: masterKey);
    final hashSalt = List<int>.generate(32, (_) => rng.nextInt(256));
    final hash = await _hashRecoveryKey(recoveryKey, hashSalt);

    return RecoveryLayerBlob(
      layers: layers,
      threshold: threshold,
      recoveryKeyHash: hash,
      recoveryKeySalt: hashSalt,
      encMasterKeyNonce: masterKeyEnc['nonce']!,
      encMasterKeyCiphertext: masterKeyEnc['ciphertext']!,
    );
  }

  /// Given a map of layer id -> typed answer, recovers as many shares as
  /// the answers allow, and if that reaches [threshold], reconstructs and
  /// returns the real master key. Returns null on anything short of that
  /// — never partial success, matching every other recovery path built
  /// this session.
  Future<List<int>?> tryRecover(Map<String, String> answers) async {
    final recovered = <ShamirShare>[];
    for (final layer in layers) {
      final answer = answers[layer.id];
      if (answer == null || answer.isEmpty) continue;
      final share = await layer.tryRecoverShare(answer);
      if (share != null) recovered.add(share);
    }
    if (recovered.length < threshold) return null;

    try {
      final recoveryKey = ShamirSecretSharing.combine(recovered);
      if (recoveryKey.length != 32) return null;
      final computedHash = await _hashRecoveryKey(recoveryKey, recoveryKeySalt);
      if (!_constantTimeEquals(computedHash, recoveryKeyHash)) return null;

      final crypto = CryptoServiceProvider.instance;
      final masterKey = await crypto.decrypt(
        key: recoveryKey,
        nonce: encMasterKeyNonce,
        ciphertext: encMasterKeyCiphertext,
      );
      return masterKey.length == 32 ? masterKey : null;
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
        'layers': layers.map((l) => l.toJson()).toList(),
        'threshold': threshold,
        'recovery_key_hash': recoveryKeyHash,
        'recovery_key_salt': base64Encode(recoveryKeySalt),
        'enc_master_key_nonce': base64Encode(encMasterKeyNonce),
        'enc_master_key_ciphertext': base64Encode(encMasterKeyCiphertext),
      };

  factory RecoveryLayerBlob.fromJson(Map<String, dynamic> json) => RecoveryLayerBlob(
        layers: (json['layers'] as List<dynamic>).map((e) => RecoveryLayer.fromJson(e as Map<String, dynamic>)).toList(),
        threshold: json['threshold'] as int,
        recoveryKeyHash: json['recovery_key_hash'] as String,
        recoveryKeySalt: base64Decode(json['recovery_key_salt'] as String),
        encMasterKeyNonce: base64Decode(json['enc_master_key_nonce'] as String),
        encMasterKeyCiphertext: base64Decode(json['enc_master_key_ciphertext'] as String),
      );
}

/// Stored as a SEPARATE file, not in the main vault's clear header —
/// unlike the duress/emergency blocks, this can grow large (many layers,
/// each with a prompt string), and keeping it separate avoids bloating
/// the primary vault file's header for something used rarely. Safe to
/// store in the clear: prompts are just questions (fine to show), and
/// each share is individually encrypted under its own answer-derived
/// key — nothing here is readable without the matching answer.
class RecoveryLayerStore {
  static Future<File> _file({String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final dir = await getApplicationDocumentsDirectory();
    final name = id == null ? 'default.recovery_layers.json' : 'vault_$id.recovery_layers.json';
    return File('${dir.path}/vaults/$name');
  }

  static Future<void> save(RecoveryLayerBlob blob, {String? vaultId}) async {
    final file = await _file(vaultId: vaultId);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(blob.toJson()));
  }

  static Future<void> clear({String? vaultId}) async {
    final file = await _file(vaultId: vaultId);
    if (await file.exists()) await file.delete();
  }

  /// Loads WITHOUT needing any password — the whole point is this works
  /// when the master password is lost. Returns null if nothing is
  /// configured; never throws.
  static Future<RecoveryLayerBlob?> load({String? vaultId}) async {
    try {
      final file = await _file(vaultId: vaultId);
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return RecoveryLayerBlob.fromJson(json);
    } catch (_) {
      return null;
    }
  }
}
