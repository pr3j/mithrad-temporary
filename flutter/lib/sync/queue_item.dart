import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../crypto/crypto_service_provider.dart';
import 'ed25519_signer.dart';

enum QueueOperation { create, update, delete }

/// A single pending change, originated by one device, waiting for the
/// admin's signature before any device (including the one that made the
/// change) applies it to its local vault copy.
///
/// The payload is encrypted with the vault's master key — every paired
/// device is assumed to know the vault password (see the family-vaults
/// open question flagged earlier; this reuses that same assumption) — so
/// only devices with the vault genuinely unlocked can read what changed.
/// What the admin signs is a hash of the payload plus the item's
/// metadata, never the payload itself, so verifying a signature never
/// requires being able to decrypt anything.
class QueueItem {
  final String id;
  final String originDeviceId;
  final DateTime createdAt;
  final QueueOperation operation;
  final String entryId;
  final List<int>? encryptedPayload; // null for delete
  final List<int>? payloadNonce; // null for delete

  QueueItem({
    required this.id,
    required this.originDeviceId,
    required this.createdAt,
    required this.operation,
    required this.entryId,
    this.encryptedPayload,
    this.payloadNonce,
  });

  static Future<QueueItem> create({
    required String originDeviceId,
    required QueueOperation operation,
    required String entryId,
    required List<int> masterKey,
    String? entryJson, // required for create/update, ignored for delete
    /// Only meaningful for update -- the target entry's `updatedAt` as
    /// THIS device saw it when this proposal was built. Wrapped inside
    /// the encrypted payload alongside the entry itself (not a separate
    /// unencrypted QueueItem field) specifically so it's covered by the
    /// SAME payload-hash the admin signs in signableBytes() -- a
    /// tampered baseUpdatedAt would change the ciphertext, change the
    /// hash, and invalidate the signature, the same way tampering with
    /// the entry data itself already would. Mirrors Rust's
    /// SyncEntryPayload.base_updated_at (sync/apply.rs), which lives
    /// inside its encrypted payload for the identical reason.
    int? baseUpdatedAt,
  }) async {
    List<int>? encPayload;
    List<int>? nonce;
    if (operation != QueueOperation.delete) {
      if (entryJson == null) {
        throw ArgumentError('entryJson is required for create/update operations');
      }
      final crypto = CryptoServiceProvider.instance;
      // Update wraps the entry with its conflict-check baseline; Create
      // sends the raw entry JSON unwrapped, unchanged from before this
      // field existed -- see decryptEntryPayload below for the matching
      // unwrap logic.
      final wirePayload = operation == QueueOperation.update
          ? jsonEncode({'entry': jsonDecode(entryJson), 'base_updated_at': baseUpdatedAt})
          : entryJson;
      final enc = await crypto.encrypt(key: masterKey, plaintext: utf8.encode(wirePayload));
      encPayload = enc['ciphertext'];
      nonce = enc['nonce'];
    }
    return QueueItem(
      id: const Uuid().v4(),
      originDeviceId: originDeviceId,
      createdAt: DateTime.now(),
      operation: operation,
      entryId: entryId,
      encryptedPayload: encPayload,
      payloadNonce: nonce,
    );
  }

  /// Decrypts the RAW payload bytes as a string -- only meaningful for
  /// create/update, and only possible on a device that actually has the
  /// vault unlocked. For update, this is the WRAPPED
  /// `{entry, base_updated_at}` JSON, not the entry alone -- use
  /// decryptEntryPayload to get an already-unwrapped (entryJson,
  /// baseUpdatedAt) pair regardless of operation.
  Future<String?> decryptPayload(List<int> masterKey) async {
    if (encryptedPayload == null || payloadNonce == null) return null;
    final crypto = CryptoServiceProvider.instance;
    final plaintext = await crypto.decrypt(key: masterKey, nonce: payloadNonce!, ciphertext: encryptedPayload!);
    return utf8.decode(plaintext);
  }

  /// Decrypts and unwraps the payload into (entry JSON, baseUpdatedAt),
  /// handling create's unwrapped shape and update's wrapped shape
  /// uniformly so callers (VaultProvider.tryApplyQueueItem, the conflict
  /// list) don't each need to know which operation implies which wire
  /// shape. baseUpdatedAt is always null for create (nothing to
  /// conflict-check against) and for delete (no payload at all).
  Future<({String entryJson, int? baseUpdatedAt})?> decryptEntryPayload(List<int> masterKey) async {
    final raw = await decryptPayload(masterKey);
    if (raw == null) return null;
    if (operation == QueueOperation.update) {
      final wrapper = jsonDecode(raw) as Map<String, dynamic>;
      final entryJson = jsonEncode(wrapper['entry']);
      final baseUpdatedAt = (wrapper['base_updated_at'] as num?)?.toInt();
      return (entryJson: entryJson, baseUpdatedAt: baseUpdatedAt);
    }
    return (entryJson: raw, baseUpdatedAt: null);
  }

  /// The canonical bytes the admin actually signs. Deterministic and
  /// independent of payload content/size — verifying a signature never
  /// needs to decrypt anything, just recompute this and check it matches.
  Future<List<int>> signableBytes() async {
    final crypto = CryptoServiceProvider.instance;
    final payloadHash = encryptedPayload == null
        ? List<int>.filled(32, 0)
        : await crypto.sha256(encryptedPayload!);
    final canonical = jsonEncode({
      'id': id,
      'origin': originDeviceId,
      'created_at': createdAt.toIso8601String(),
      'op': operation.name,
      'entry_id': entryId,
      'payload_hash': payloadHash.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    });
    return utf8.encode(canonical);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'origin_device_id': originDeviceId,
        'created_at': createdAt.toIso8601String(),
        'operation': operation.name,
        'entry_id': entryId,
        'encrypted_payload': encryptedPayload == null ? null : base64Encode(encryptedPayload!),
        'payload_nonce': payloadNonce == null ? null : base64Encode(payloadNonce!),
      };

  factory QueueItem.fromJson(Map<String, dynamic> json) => QueueItem(
        id: json['id'] as String,
        originDeviceId: json['origin_device_id'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        operation: QueueOperation.values.byName(json['operation'] as String),
        entryId: json['entry_id'] as String,
        encryptedPayload: json['encrypted_payload'] == null ? null : base64Decode(json['encrypted_payload'] as String),
        payloadNonce: json['payload_nonce'] == null ? null : base64Decode(json['payload_nonce'] as String),
      );
}

/// The admin's signed verdict on a QueueItem. Every device — not just the
/// admin — can verify this against the admin's public key it already has
/// on file from pairing; that's what makes approval unforgeable rather
/// than a UI-level "trust me" flag.
class QueueApproval {
  final String queueItemId;
  final DateTime approvedAt;
  final List<int> signature;

  const QueueApproval({required this.queueItemId, required this.approvedAt, required this.signature});

  static Future<QueueApproval> sign(QueueItem item, Ed25519KeyPair adminKeyPair) async {
    final sig = await adminKeyPair.sign(await item.signableBytes());
    return QueueApproval(queueItemId: item.id, approvedAt: DateTime.now(), signature: sig);
  }

  Future<bool> verify(QueueItem item, List<int> trustedAdminPublicKeyBytes) async {
    if (item.id != queueItemId) return false;
    return ed25519Verify(
      message: await item.signableBytes(),
      signatureBytes: signature,
      publicKeyBytes: trustedAdminPublicKeyBytes,
    );
  }

  Map<String, dynamic> toJson() => {
        'queue_item_id': queueItemId,
        'approved_at': approvedAt.toIso8601String(),
        'signature': base64Encode(signature),
      };

  factory QueueApproval.fromJson(Map<String, dynamic> json) => QueueApproval(
        queueItemId: json['queue_item_id'] as String,
        approvedAt: DateTime.parse(json['approved_at'] as String),
        signature: base64Decode(json['signature'] as String),
      );
}
