import 'dart:convert';
import '../vault/models/entry.dart';
import '../vault/providers/vault_provider.dart';
import 'device_identity.dart';
import 'admin_identity.dart';
import 'discovery.dart';
import 'ed25519_signer.dart';
import 'pairing.dart';
import 'pending_queue_store.dart';
import 'pending_sync_apply_store.dart';
import 'sync_conflict_store.dart';
import 'queue_item.dart';
import 'sync_transport.dart';

/// Ties together everything else in lib/sync/ — identity, pairing,
/// queue/approval crypto, discovery, and transport — into something that
/// actually moves bytes between two devices on a LAN.
///
/// HONESTY, FRONT AND CENTER: this is the one piece of this entire
/// session that has NOT been verified the way almost everything else
/// was. The crypto (Ed25519, the AES layers underneath) was checked
/// against real library APIs and, where it mattered most (Shamir
/// sharing), against an independently-executed reference implementation.
/// This class has had none of that — there is no way to run two Dart
/// processes and watch them actually find and talk to each other in this
/// sandbox. Every method here is written as carefully as the rest of
/// this session's work, and cross-checked against the actual signatures
/// of everything it calls — but "carefully written" and "tested" are not
/// the same claim, and this is the one place in the whole engagement
/// where that gap is real rather than a formality.
class SyncService {
  SyncService._();
  static final instance = SyncService._();

  final SyncDiscovery _discovery = SyncDiscovery();
  final SyncServer _server = SyncServer();
  VaultProvider? _vault;
  Ed25519KeyPair? _unlockedAdminKeyPair; // only set on the admin device, only while its passphrase-protected key is in memory

  /// Admin-approved queue items that arrived while the vault wasn't
  /// unlocked, so applying them had to be deferred rather than lost --
  /// mirrors Rust's AppState.pending_sync_applies (src-tauri/src/main.rs)
  /// exactly. Mirrored to disk via PendingSyncApplyStore (see
  /// _ensurePendingSyncLoaded/_persistPendingSync below) so an app
  /// restart while something's pending doesn't lose it -- that used to
  /// be an explicitly-acknowledged gap here; fixed.
  final List<QueueItem> _pendingApplies = [];

  /// Whether _pendingApplies has already been loaded from
  /// PendingSyncApplyStore this process lifetime -- checked so
  /// _ensurePendingSyncLoaded (called from retryPendingApplies on every
  /// VaultProvider notification, and from _handleQueueApprovalPush on
  /// every incoming push) only actually hits disk once, not on every
  /// call. Unlike Rust's equivalent guard (pending_sync_loaded_for,
  /// keyed by vault_path), this store isn't vault-scoped -- see
  /// PendingSyncApplyStore's own doc comment for why a flat boolean is
  /// the right match for this store's existing (also unscoped) design,
  /// not a simplification that loses anything real.
  bool _pendingSyncLoaded = false;

  /// Approved sync Update items whose target entry had moved (a
  /// different updatedAt than the proposing device expected) at apply
  /// time -- see VaultProvider.tryApplyQueueItem's SyncApplyOutcome.
  /// conflict. NOT retried the way _pendingApplies is: waiting doesn't
  /// resolve a real divergence between two devices' edits. Sits here
  /// until a human picks a side via resolveSyncConflict. Mirrored to
  /// disk via SyncConflictStore the same way _pendingApplies is.
  final List<QueueItem> _syncConflicts = [];

  /// Same purpose as _pendingSyncLoaded, for _syncConflicts's own store.
  bool _syncConflictsLoaded = false;

  /// The most recently generated pairing offer, kept only for its stated
  /// validity window — this is what lets _handlePairingRequest actually
  /// decrypt an incoming request. One active pairing window at a time,
  /// matching the natural UX (admin taps "show QR", that's the window,
  /// it closes on its own once the offer expires).
  PairingOffer? _activeOffer;

  List<DiscoveredDevice> _lastKnownDevices = [];
  Stream<List<DiscoveredDevice>> get discoveredDevices => _discovery.devices;

  /// Whether this device's sync server is currently running (startAsMember
  /// or startAsAdmin succeeded and stop() hasn't been called since). UI
  /// state should read this rather than track its own copy, since it can
  /// legitimately outlive a single screen — sync keeps running as the
  /// person navigates elsewhere.
  bool get isRunning => _server.port != null;

  /// Whether THIS device currently holds the unlocked admin signing key
  /// in memory. False for a member device, and false for an admin device
  /// that hasn't called startAsAdmin with the right passphrase yet this
  /// session (the key file exists, but nothing's unlocked it).
  bool get isAdminUnlocked => _unlockedAdminKeyPair != null;

  /// Call once, e.g. from the sync setup screen, before anything else here.
  ///
  /// Also listens for every VaultProvider change notification and
  /// retries any deferred sync applies each time -- VaultProvider
  /// doesn't expose a narrower "just unlocked" event of its own, but
  /// notifyListeners() already fires immediately after every place
  /// _isUnlocked flips to true (password/pattern/security-question/
  /// emergency-access unlock, nine call sites total), so listening
  /// broadly here is far less error-prone than hooking each of those
  /// individually. Safe to fire on every unrelated notification too --
  /// retryPendingApplies() bails out immediately whenever the pending
  /// list is empty or the vault still isn't unlocked, so the extra calls
  /// cost nothing (same "cheap no-op, safe to call unconditionally"
  /// design as the Rust side's drain_pending_sync_applies).
  void bindVault(VaultProvider vault) {
    _vault?.removeListener(retryPendingApplies);
    _vault = vault;
    _vault!.addListener(retryPendingApplies);
  }

  /// Retries every queue item deferred by a previous stillPending
  /// outcome in _handleQueueApprovalPush below -- mirrors Rust's
  /// drain_pending_sync_applies exactly: only StillPending re-queues;
  /// Applied and Failed both drop out of the list for good (Applied
  /// because it's done, Failed because the same input would fail
  /// identically every time, so retrying it would be pointless).
  ///
  /// NOTE on scope: unlike Rust, this does not (and should not) check
  /// per-tier access policy -- Flutter has no per-tier cryptographic key
  /// at all (a single flat master key covers every tier; see
  /// VaultProvider's _masterKey), so PIN/time-window/travel-mode gating
  /// here is a UI-layer convenience, not a data-layer control, on every
  /// other VaultProvider method too (addEntry/updateEntry/deleteEntry/
  /// decrypt all already bypass it identically). Adding a tier-policy
  /// check to just this one method would be inconsistent with the rest
  /// of this platform's actual security model, not a fix -- so the
  /// "doesn't retry a time-window/travel-mode-gated item" gap this
  /// mirrors from Rust's drain_pending_sync_applies genuinely doesn't
  /// apply here: there's no such gate on this path to begin with.
  Future<void> retryPendingApplies() async {
    await _ensurePendingSyncLoaded();
    if (_pendingApplies.isEmpty || _vault == null || !_vault!.isUnlocked) return;
    final items = List<QueueItem>.from(_pendingApplies);
    _pendingApplies.clear();
    for (final item in items) {
      final outcome = await _vault!.tryApplyQueueItem(item);
      if (outcome == SyncApplyOutcome.stillPending) {
        _pendingApplies.add(item);
      } else if (outcome == SyncApplyOutcome.conflict) {
        await recordSyncConflict(item);
      }
    }
    await _persistPendingSync();
  }

  /// Loads any pending-sync items persisted from a previous session, at
  /// most once per process lifetime (see _pendingSyncLoaded). Missing or
  /// corrupt file is treated as "nothing to load" by PendingSyncApplyStore
  /// itself, not an error here.
  Future<void> _ensurePendingSyncLoaded() async {
    if (_pendingSyncLoaded) return;
    _pendingSyncLoaded = true;
    final loaded = await PendingSyncApplyStore.loadAll();
    for (final item in loaded) {
      if (!_pendingApplies.any((q) => q.id == item.id)) {
        _pendingApplies.add(item);
      }
    }
  }

  /// Mirrors the current in-memory _pendingApplies list to disk.
  /// Best-effort, matching this file's established pattern for
  /// background/network-triggered I/O (see _handleQueueApprovalPush's
  /// own try/catch) -- a write failure here (e.g. disk full) shouldn't
  /// propagate and disrupt whatever just successfully updated the
  /// in-memory list; it just means this specific durability improvement
  /// silently doesn't apply for that attempt, not that the in-memory
  /// state (which is still correct) is lost.
  Future<void> _persistPendingSync() async {
    try {
      await PendingSyncApplyStore.saveAll(_pendingApplies);
    } catch (_) {
      // Best-effort -- see doc comment above.
    }
  }

  /// Records a newly-detected sync conflict (SyncApplyOutcome.conflict)
  /// for later human review, deduping by item id and persisting to disk
  /// immediately -- mirrors Rust's AppState.queue_sync_conflict
  /// (main.rs). Called from both _handleQueueApprovalPush (first
  /// attempt) and retryPendingApplies (retry), so the two can't diverge
  /// in how a conflict gets recorded.
  Future<void> recordSyncConflict(QueueItem item) async {
    await _ensureSyncConflictsLoaded();
    if (!_syncConflicts.any((q) => q.id == item.id)) {
      _syncConflicts.add(item);
      await _persistSyncConflicts();
    }
  }

  Future<void> _ensureSyncConflictsLoaded() async {
    if (_syncConflictsLoaded) return;
    _syncConflictsLoaded = true;
    final loaded = await SyncConflictStore.loadAll();
    for (final item in loaded) {
      if (!_syncConflicts.any((q) => q.id == item.id)) {
        _syncConflicts.add(item);
      }
    }
  }

  Future<void> _persistSyncConflicts() async {
    try {
      await SyncConflictStore.saveAll(_syncConflicts);
    } catch (_) {
      // Best-effort -- see _persistPendingSync's doc comment.
    }
  }

  /// Lists every recorded sync conflict this device currently has
  /// decrypted values for -- a conflict the vault can't currently
  /// decrypt (locked) is silently omitted rather than erroring the whole
  /// call out. `local` is null if the entry no longer exists on this
  /// device at all (deleted since the conflict was recorded).
  Future<List<SyncConflictSummary>> listSyncConflicts() async {
    if (_vault == null) return [];
    await _ensureSyncConflictsLoaded();

    final out = <SyncConflictSummary>[];
    for (final item in _syncConflicts) {
      final decoded = await _vault!.decryptQueueItemPayload(item);
      if (decoded == null) continue; // not accessible right now -- skip, don't error the whole list
      Entry incoming;
      try {
        incoming = Entry.fromJson(jsonDecode(decoded.entryJson) as Map<String, dynamic>);
      } catch (_) {
        continue; // malformed -- nothing useful to show for this one
      }
      final local = _vault!.allEntries.where((e) => e.id == item.entryId).firstOrNull;
      out.add(SyncConflictSummary(itemId: item.id, entryId: item.entryId, local: local, incoming: incoming));
    }
    return out;
  }

  /// Resolves a previously-flagged sync conflict once a human has
  /// reviewed both sides via listSyncConflicts and picked one. Mirrors
  /// Rust's resolve_sync_conflict (main.rs) exactly:
  ///   - keepIncoming = true: applies the incoming update's fields
  ///     unconditionally (VaultProvider.forceApplyQueueItem), bypassing
  ///     the conflict check that flagged it. Fails (returns false) if
  ///     the local entry no longer exists -- deliberately NOT treated as
  ///     "re-create the entry," since resurrecting an intentionally-
  ///     deleted entry from an unrelated edit isn't really "keeping the
  ///     incoming version" in any meaningful sense.
  ///   - keepIncoming = false: the local version wins by doing nothing
  ///     to the entry -- just removes the conflict record.
  /// Either way, the conflict is removed from the list (and its disk
  /// mirror) once resolved.
  Future<bool> resolveSyncConflict(String itemId, {required bool keepIncoming}) async {
    await _ensureSyncConflictsLoaded();
    final idx = _syncConflicts.indexWhere((q) => q.id == itemId);
    if (idx == -1) return false;
    final item = _syncConflicts.removeAt(idx);
    await _persistSyncConflicts();

    if (keepIncoming) {
      if (_vault == null) return false;
      return _vault!.forceApplyQueueItem(item);
    }
    return true; // keepIncoming == false: local wins by construction
  }

  // ── Starting up ──────────────────────────────────────────────────────

  /// Starts this device as a plain (non-admin) member: listens for other
  /// devices' announcements, runs a server to receive approval broadcasts.
  Future<void> startAsMember() async {
    final identity = await DeviceIdentity.load();
    await _startServerAndAnnounce(identity, isAdmin: false);
    await _discovery.startListening();
    _discovery.devices.listen((d) => _lastKnownDevices = d);
  }

  /// Starts this device as the admin: same as startAsMember, plus this
  /// device's server also accepts pairing requests and queue-item
  /// pushes. [passphrase] unlocks (or creates, first time) the admin
  /// signing key — kept in memory only while the app considers itself
  /// "the admin device," never persisted in plaintext (see
  /// admin_identity.dart).
  Future<bool> startAsAdmin(String passphrase) async {
    final identity = await DeviceIdentity.load();
    Ed25519KeyPair? adminKeyPair;
    if (await AdminIdentity.existsOnThisDevice()) {
      adminKeyPair = await AdminIdentity.unlock(passphrase);
      if (adminKeyPair == null) return false; // wrong passphrase
    } else {
      adminKeyPair = await AdminIdentity.generateAndSave(passphrase);
      await TrustedDeviceStore.addOrUpdate(TrustedDevice(
        deviceId: identity.deviceId,
        publicKeyBytes: adminKeyPair.publicKeyBytes,
        displayName: 'This device',
        pairedAt: DateTime.now(),
        isAdmin: true,
      ));
    }
    _unlockedAdminKeyPair = adminKeyPair;
    await _startServerAndAnnounce(identity, isAdmin: true);
    await _discovery.startListening();
    _discovery.devices.listen((d) => _lastKnownDevices = d);
    return true;
  }

  Future<void> stop() async {
    await _server.stop();
    await _discovery.dispose();
    _unlockedAdminKeyPair = null;
    _activeOffer = null;
  }

  Future<void> _startServerAndAnnounce(DeviceIdentity identity, {required bool isAdmin}) async {
    final port = await _server.start(onMessage: _handleIncomingMessage);
    await _discovery.startAnnouncing(
      deviceId: identity.deviceId,
      deviceName: isAdmin ? 'Admin device' : 'Member device',
      tcpPort: port,
    );
  }

  // ── Pairing (run on the ADMIN device to produce a QR code) ──────────

  /// Generates a QR payload for a new device to scan. Requires this
  /// device to currently hold the unlocked admin key (i.e.
  /// startAsAdmin succeeded). Remembers the offer so an incoming
  /// pairing_request can actually be decrypted — see _activeOffer.
  String? generatePairingQr() {
    final kp = _unlockedAdminKeyPair;
    if (kp == null) return null;
    final offer = PairingOffer.create(kp.publicKeyBytes);
    _activeOffer = offer;
    return offer.toQrPayload();
  }

  // ── Pairing (run on the JOINING device after scanning a QR code) ────

  /// Parses a scanned QR payload, finds the admin device among currently
  /// discovered devices (by trying every discovered device — the admin's
  /// device ID isn't in the QR payload itself, only its public key is,
  /// so the encrypted handshake succeeding is the real proof of which
  /// discovered device is actually the admin), and sends this device's
  /// pairing response. Returns true only once the admin device has
  /// actually acknowledged and recorded this device as trusted.
  Future<bool> pairUsingScannedQr(String qrPayload, {required String displayName}) async {
    final offer = PairingOffer.fromQrPayload(qrPayload);
    if (offer == null) return false; // malformed or expired

    final response = await PairingResponse.fromThisDevice(displayName);
    final enc = await response.encryptFor(offer);

    for (final device in _lastKnownDevices) {
      final result = await SyncClient.send(
        address: device.address,
        port: device.tcpPort,
        message: {
          'type': 'pairing_request',
          'nonce': base64Encode(enc['nonce']!),
          'ciphertext': base64Encode(enc['ciphertext']!),
        },
      );
      if (result != null && result['type'] == 'pairing_ack' && result['ok'] == true) {
        // Trust flows from having scanned the QR code (the physical act
        // of proximity), not from this ack — but recording the admin's
        // identity locally is still needed so future queue pushes know
        // where to send things.
        await TrustedDeviceStore.addOrUpdate(TrustedDevice(
          deviceId: result['admin_device_id'] as String? ?? device.deviceId,
          publicKeyBytes: offer.adminPublicKeyBytes,
          displayName: result['admin_name'] as String? ?? device.deviceName,
          pairedAt: DateTime.now(),
          isAdmin: true,
        ));
        return true;
      }
    }
    return false; // admin device not found among currently-discovered devices
  }

  // ── Pushing a local change to the admin for approval ─────────────────

  Future<bool> pushLocalChange(QueueItem item) async {
    final admin = await TrustedDeviceStore.currentAdmin();
    if (admin == null) return false;

    final device = _lastKnownDevices.where((d) => d.deviceId == admin.deviceId).firstOrNull;
    if (device == null) return false; // admin device not currently reachable on the LAN

    final result = await SyncClient.send(
      address: device.address,
      port: device.tcpPort,
      message: {'type': 'queue_item_push', 'item': item.toJson()},
    );
    return result != null && result['type'] == 'ack';
  }

  // ── Admin: reviewing and approving pending items ─────────────────────

  Future<List<QueueItem>> loadPendingQueue() => PendingQueueStore.loadAll();

  /// Signs [item] with the admin key, applies it to THIS device's vault,
  /// removes it from the pending queue, and broadcasts the signed
  /// approval to every other trusted device currently reachable. Devices
  /// that are offline right now simply won't get it until they're next
  /// reachable and something pushes to them again — there's no retry
  /// queue for outbound approvals in this version.
  Future<bool> approveQueueItem(QueueItem item) async {
    final adminKey = _unlockedAdminKeyPair;
    if (adminKey == null || _vault == null) return false;

    final approval = await QueueApproval.sign(item, adminKey);
    final applied = await _vault!.applyQueueItem(item);
    if (!applied) return false;

    await PendingQueueStore.remove(item.id);

    final allDevices = await TrustedDeviceStore.loadAll();
    for (final trusted in allDevices) {
      final device = _lastKnownDevices.where((d) => d.deviceId == trusted.deviceId).firstOrNull;
      if (device == null) continue; // not currently reachable — skip, don't block on it
      await SyncClient.send(
        address: device.address,
        port: device.tcpPort,
        message: {
          'type': 'queue_approval_push',
          'item': item.toJson(),
          'approval': approval.toJson(),
        },
      );
    }
    return true;
  }

  // ── Server-side message dispatch ──────────────────────────────────────

  Future<Map<String, dynamic>?> _handleIncomingMessage(Map<String, dynamic> message) async {
    switch (message['type']) {
      case 'pairing_request':
        return _handlePairingRequest(message);
      case 'queue_item_push':
        return _handleQueueItemPush(message);
      case 'queue_approval_push':
        return _handleQueueApprovalPush(message);
      default:
        return null;
    }
  }

  Future<Map<String, dynamic>?> _handlePairingRequest(Map<String, dynamic> message) async {
    final adminKey = _unlockedAdminKeyPair;
    final offer = _activeOffer;
    if (adminKey == null || offer == null) {
      return {'type': 'pairing_ack', 'ok': false};
    }

    try {
      final nonce = base64Decode(message['nonce'] as String);
      final ciphertext = base64Decode(message['ciphertext'] as String);
      final response = await PairingResponse.decryptFrom(offer, nonce: nonce, ciphertext: ciphertext);
      if (response == null) return {'type': 'pairing_ack', 'ok': false}; // wrong/expired token

      final identity = await DeviceIdentity.load();
      await TrustedDeviceStore.addOrUpdate(TrustedDevice(
        deviceId: response.deviceId,
        publicKeyBytes: _hexToBytes(response.devicePublicKeyHex),
        displayName: response.displayName,
        pairedAt: DateTime.now(),
        isAdmin: false,
      ));

      return {
        'type': 'pairing_ack',
        'ok': true,
        'admin_device_id': identity.deviceId,
        'admin_name': 'Admin device',
      };
    } catch (_) {
      return {'type': 'pairing_ack', 'ok': false};
    }
  }

  Future<Map<String, dynamic>?> _handleQueueItemPush(Map<String, dynamic> message) async {
    if (_unlockedAdminKeyPair == null) return null; // only the admin accepts pushes
    try {
      final item = QueueItem.fromJson(message['item'] as Map<String, dynamic>);
      await PendingQueueStore.add(item);
      return {'type': 'ack'};
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _handleQueueApprovalPush(Map<String, dynamic> message) async {
    if (_vault == null) return null;
    try {
      final item = QueueItem.fromJson(message['item'] as Map<String, dynamic>);
      final approval = QueueApproval.fromJson(message['approval'] as Map<String, dynamic>);

      final admin = await TrustedDeviceStore.currentAdmin();
      if (admin == null) return null;

      final valid = await approval.verify(item, admin.publicKeyBytes);
      if (!valid) return null; // forged or corrupted — never apply

      await _ensurePendingSyncLoaded();
      final outcome = await _vault!.tryApplyQueueItem(item);
      if (outcome == SyncApplyOutcome.stillPending) {
        // Vault locked (or otherwise not accessible) right now -- queue
        // it rather than lose it. Drained by retryPendingApplies, wired
        // in bindVault to fire on every VaultProvider change
        // notification, including the next unlock. Persisted to disk
        // too (see _persistPendingSync/PendingSyncApplyStore) so it
        // survives an app restart while still pending.
        if (!_pendingApplies.any((q) => q.id == item.id)) {
          _pendingApplies.add(item);
          await _persistPendingSync();
        }
      } else if (outcome == SyncApplyOutcome.conflict) {
        // The target entry moved since this update was proposed -- don't
        // guess which side wins, record it for a human to resolve via
        // resolveSyncConflict.
        await recordSyncConflict(item);
      }
      // Ack once the signature is verified, regardless of whether
      // applying happened immediately, was deferred, or genuinely
      // failed -- matches Rust's handle_queue_approval_push
      // (src-tauri/src/sync/service.rs), which acks unconditionally
      // after a valid signature for the same reason: the admin's own
      // pending-queue bookkeeping (removing the approved item from ITS
      // list, see approveQueueItem) shouldn't be gated on whether THIS
      // device happens to be unlocked right now. PREVIOUSLY this method
      // only acked when applied==true, meaning a locked member device
      // silently dropped the item with no ack -- not that it mattered
      // for the admin's own flow (approveQueueItem doesn't check
      // SyncClient.send's result at all, a separate, already-flagged
      // "no retry queue for outbound approvals" gap -- see this class's
      // doc comment), but it meant THIS device had no way to ever get
      // the item again. That's what stillPending/retryPendingApplies
      // now fixes.
      return {'type': 'ack'};
    } catch (_) {
      return null;
    }
  }

  static List<int> _hexToBytes(String hex) {
    final clean = hex.length.isOdd ? '0$hex' : hex;
    return [for (var i = 0; i < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16)];
  }
}

/// One flagged sync-Update conflict, ready for a human to review --
/// mirrors Rust's SyncConflictSummary (main.rs). `local` is null if the
/// entry no longer exists on this device at all (deleted since the
/// conflict was recorded) -- see SyncService.resolveSyncConflict's doc
/// comment for what that means for resolution.
class SyncConflictSummary {
  final String itemId;
  final String entryId;
  final Entry? local;
  final Entry incoming;

  const SyncConflictSummary({
    required this.itemId,
    required this.entryId,
    required this.local,
    required this.incoming,
  });
}
