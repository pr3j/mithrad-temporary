import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../../crypto/crypto_service_provider.dart';
import '../../services/attachment_service.dart';
import '../../services/backup_service.dart';
import '../models/access_policy.dart';
import '../models/chaos.dart';
import '../models/entry.dart';
import '../models/tier.dart';
import '../models/vault.dart';
import '../vault_format.dart';
import '../decoy_vault_sync.dart';
import '../vault_registry.dart';
import '../emergency_blob.dart';
import '../recovery_layers.dart';
import '../tier_lock.dart';
import '../models/auth_chain.dart' hide EmergencyBlob;
import '../../sync/queue_item.dart';
import '../../sync/device_identity.dart';

/// Outcome of one attempt to apply a single admin-approved sync queue
/// item to this device's own vault right now. Mirrors Rust's
/// SyncApplyOutcome (src-tauri/src/main.rs) exactly, and for the same
/// reason: these are genuinely different shapes needing different
/// handling.
///   - stillPending: vault isn't unlocked right now. Retryable -- the
///     exact same item may well succeed once it unlocks.
///   - conflict: an update was attempted, but the target entry's
///     current updatedAt didn't match the baseUpdatedAt the proposing
///     device expected -- something else changed it since (a local
///     edit, or an earlier sync already applied here). NOT retryable by
///     waiting (the divergence doesn't resolve itself the way
///     stillPending's cause does), but also not dropped -- a human needs
///     to pick a side. See SyncConflictStore/SyncService.listSyncConflicts.
///   - failed: actually attempted and failed (malformed/undecryptable
///     payload, bad JSON, target entry missing). NOT retryable: the
///     same input fails identically every time, so retrying it would be
///     pointless.
///   - applied: succeeded.
enum SyncApplyOutcome { applied, stillPending, conflict, failed }

class VaultProvider extends ChangeNotifier {
  TieredVault? _vault;
  Tier _selectedTier = Tier.mid;
  List<Entry> _entries = [];
  bool _isUnlocked = false;
  bool _isLoading = false;
  String? _error;

  /// The derived master key for the currently-open vault. Lives ONLY in
  /// memory, never persisted. Null means either nothing is open, or what's
  /// open is an in-memory decoy (see [createDecoyVault]) — in both cases
  /// [saveToDisk] must be a safe no-op so a wrong password can never
  /// overwrite real vault data.
  List<int>? _masterKey;

  /// Tiers whose quick-PIN has been correctly entered THIS session.
  /// Session-only, in-memory, never persisted -- cleared on [lock] so a
  /// tier PIN can never outlive the vault session it was entered in.
  /// Whether a tier actually needs re-checking on the next entry open
  /// also depends on that tier's own `rememberForSession` setting (see
  /// [tierNeedsPinPrompt]) -- being in this set is necessary but not
  /// always sufficient to skip the prompt.
  final Set<Tier> _unlockedTiers = {};

  /// Duress-suffix config, carried in the file's clear header (see
  /// vault_format.dart for why). Kept resident after unlock so it survives
  /// into subsequent saves instead of silently vanishing after one edit.
  DuressConfig? _duressConfig;

  /// Emergency (Shamir) recovery config, same carry-through-saves pattern
  /// as _duressConfig — see vault_format.dart / emergency_blob.dart.
  EmergencyBlob? _emergencyBlob;
  bool get hasEmergencyAccessConfigured => _emergencyBlob != null;
  int? get emergencyThreshold => _emergencyBlob?.threshold;
  int? get emergencyTotal => _emergencyBlob?.total;

  /// Read-only decrypt of a pending queue item's payload, for the admin
  /// approval screen to show what's actually being approved before they
  /// approve it -- title/username, not just an opaque "update to entry
  /// abc123". Never hands the master key itself out to UI code, same
  /// discipline as every other method here; returns null for delete
  /// operations (nothing to preview) or if the vault isn't unlocked.
  Future<String?> previewQueueItem(QueueItem queueItem) async {
    if (_masterKey == null) return null;
    return queueItem.decryptPayload(_masterKey!);
  }

  /// Same discipline as previewQueueItem, but returns the UNWRAPPED
  /// (entryJson, baseUpdatedAt) pair -- for SyncService's conflict list,
  /// which needs to compare the incoming entry's fields against the
  /// current local entry's, not just show a preview string.
  Future<({String entryJson, int? baseUpdatedAt})?> decryptQueueItemPayload(QueueItem queueItem) async {
    if (_masterKey == null) return null;
    return queueItem.decryptEntryPayload(_masterKey!);
  }

  /// Applies an admin-approved sync queue item (see lib/sync/) to the
  /// local vault — decrypts the payload with the master key already held
  /// here (never exposed to sync code directly) and dispatches to the
  /// normal CRUD methods, so a synced change is indistinguishable from
  /// one made locally. Caller is responsible for having already verified
  /// the QueueApproval signature before calling this — this method
  /// trusts that's already done, it doesn't re-check it.
  ///
  /// Three-way outcome (see SyncApplyOutcome above) rather than a plain
  /// bool, specifically so a caller retrying a deferred item (see
  /// SyncService._pendingApplies/retryPendingApplies) can tell "still
  /// locked, try again later" apart from "tried, genuinely failed, don't
  /// bother retrying."
  Future<SyncApplyOutcome> tryApplyQueueItem(QueueItem queueItem) async {
    if (_vault == null || _masterKey == null) return SyncApplyOutcome.stillPending;
    try {
      switch (queueItem.operation) {
        case QueueOperation.delete:
          deleteEntry(queueItem.entryId);
          return SyncApplyOutcome.applied;
        case QueueOperation.create:
          final decoded = await queueItem.decryptEntryPayload(_masterKey!);
          if (decoded == null) return SyncApplyOutcome.failed;
          addEntry(Entry.fromJson(jsonDecode(decoded.entryJson) as Map<String, dynamic>));
          return SyncApplyOutcome.applied;
        case QueueOperation.update:
          final decoded = await queueItem.decryptEntryPayload(_masterKey!);
          if (decoded == null) return SyncApplyOutcome.failed;
          final incoming = Entry.fromJson(jsonDecode(decoded.entryJson) as Map<String, dynamic>);

          final current = allEntries.where((e) => e.id == queueItem.entryId).firstOrNull;
          if (current == null) return SyncApplyOutcome.failed; // nothing to update

          // baseUpdatedAt null means an old-format payload predating this
          // field -- fall back to applying rather than refusing, same as
          // Rust's apply_update.
          if (decoded.baseUpdatedAt != null && current.updatedAt != decoded.baseUpdatedAt) {
            // Something else changed this entry's updatedAt since the
            // proposing device took its snapshot -- don't guess which
            // side should win. Leave the entry untouched; caller routes
            // this to SyncConflictStore for a human to resolve via
            // SyncService.resolveSyncConflict.
            return SyncApplyOutcome.conflict;
          }
          updateEntry(incoming);
          return SyncApplyOutcome.applied;
      }
    } catch (_) {
      return SyncApplyOutcome.failed;
    }
  }

  /// Thin bool-returning wrapper over tryApplyQueueItem, kept for the
  /// admin's own immediate-apply path (SyncService.approveQueueItem),
  /// which doesn't need the locked/conflict/failed distinction -- the
  /// admin must already be looking at their own unlocked vault to
  /// approve something in the first place, so collapsing any non-applied
  /// outcome into "false" there changes nothing in practice (a
  /// self-conflict, where the admin's own entry changed again in the
  /// brief window between proposing and approving, is a rare enough edge
  /// case that it doesn't warrant its own handling on this path).
  Future<bool> applyQueueItem(QueueItem queueItem) async {
    return (await tryApplyQueueItem(queueItem)) == SyncApplyOutcome.applied;
  }

  /// Applies an update's fields unconditionally, bypassing the conflict
  /// check entirely -- for when a human has already reviewed a flagged
  /// conflict (SyncService.resolveSyncConflict) and explicitly chosen to
  /// keep the incoming version over whatever's currently on this device.
  /// Mirrors Rust's force_apply_update (sync/apply.rs) exactly, including
  /// why it's separate from tryApplyQueueItem: that method's whole
  /// contract is "only proceed if nothing changed underneath", which is
  /// specifically the check a human's explicit consent here overrides.
  Future<bool> forceApplyQueueItem(QueueItem queueItem) async {
    if (_vault == null || _masterKey == null) return false;
    if (queueItem.operation != QueueOperation.update) return false; // only updates can conflict in the first place
    try {
      final decoded = await queueItem.decryptEntryPayload(_masterKey!);
      if (decoded == null) return false;
      final incoming = Entry.fromJson(jsonDecode(decoded.entryJson) as Map<String, dynamic>);
      if (!allEntries.any((e) => e.id == queueItem.entryId)) return false; // entry gone -- see resolveSyncConflict's doc comment
      updateEntry(incoming);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Builds a QueueItem proposing to share [entry] (which must already
  /// exist in THIS device's vault the normal way — this doesn't add it
  /// locally, only packages it for other paired devices) with whichever
  /// device is the sync admin. Encrypts the whole entry — every field,
  /// including custom fields and TOTP — under the master key already
  /// held here, same discipline as applyQueueItem: the key never leaves
  /// this method. Returns null if the vault isn't unlocked or the entry
  /// can't be found; doesn't push anything over the network itself, see
  /// SyncService.pushLocalChange for that.
  ///
  /// For [operation] update, this is a WHOLESALE snapshot of the entry's
  /// CURRENT full state, not a diff of what actually changed in this
  /// edit -- see QueueItem.create's baseUpdatedAt doc comment for why
  /// that's what lets the receiving side apply it with plain replacement
  /// instead of needing a real partial-update wire format. baseUpdatedAt
  /// is set to the entry's CURRENT updatedAt (i.e. already reflecting
  /// whatever local edit just happened, not some earlier "before this
  /// edit" value) -- it's the baseline the RECEIVING device compares ITS
  /// OWN copy against at apply time.
  Future<QueueItem?> proposeEntryViaSync(String entryId, {required QueueOperation operation}) async {
    if (_vault == null || _masterKey == null) return null;
    final identity = await DeviceIdentity.load();
    if (operation == QueueOperation.delete) {
      return QueueItem.create(
        originDeviceId: identity.deviceId,
        operation: QueueOperation.delete,
        entryId: entryId,
        masterKey: _masterKey!,
      );
    }
    final entry = allEntries.where((e) => e.id == entryId).firstOrNull;
    if (entry == null) return null;
    return QueueItem.create(
      originDeviceId: identity.deviceId,
      operation: operation,
      entryId: entryId,
      masterKey: _masterKey!,
      entryJson: jsonEncode(entry.toJson()),
      baseUpdatedAt: operation == QueueOperation.update ? entry.updatedAt : null,
    );
  }

  /// True once a real (non-decoy) vault has been unlocked or created.
  bool get hasRealVault => _vault != null && _masterKey != null;

  /// Compresses+encrypts an attachment via AttachmentService, using the
  /// master key already held here rather than handing it out to screen
  /// code. Returns null on a decoy/locked vault — same guard pattern as
  /// saveToDisk, since there's no real key to encrypt with.
  Future<({String path, int size})?> importAttachment({
    required String sourcePath,
    required String entryId,
  }) async {
    if (_masterKey == null) return null;
    return AttachmentService.importAndEncrypt(
      sourcePath: sourcePath,
      masterKey: _masterKey!,
      entryId: entryId,
    );
  }

  Future<Uint8List?> decryptAttachment(String encryptedPath) async {
    if (_masterKey == null) return null;
    return AttachmentService.decrypt(encryptedPath: encryptedPath, masterKey: _masterKey!);
  }

  // Trash
  final List<Entry> _trash = [];

  // Travel mode
  bool _travelMode = false;

  TieredVault? get vault => _vault;
  Tier get selectedTier => _selectedTier;
  List<Entry> get entries => _entries;
  bool get isUnlocked => _isUnlocked;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasVault => _vault != null;
  List<Entry> get trashEntries => List.unmodifiable(_trash);
  bool get travelMode => _travelMode;

  List<Entry> get currentSlotEntries =>
      _vault?.entriesForTier(_selectedTier) ?? [];

  List<Entry> get allEntries {
    if (_vault == null) return [];
    return [
      ..._vault!.lowSlot,
      ..._vault!.midSlot,
      ..._vault!.highSlot,
    ];
  }

  int get totalCount => allEntries.length;
  int get trashCount => _trash.length;

  void selectTier(Tier tier) {
    _selectedTier = tier;
    notifyListeners();
  }

  Future<void> loadVault(TieredVault vault) async {
    _vault = vault;
    _entries = vault.entriesForTier(_selectedTier);
    _isUnlocked = true;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  /// Creates a brand-new, REAL, encrypted vault protected by [password] and
  /// immediately persists it to disk. This is the only code path that
  /// should ever establish a new vault's master key — every salt below is
  /// freshly random, never zero-filled.
  Future<void> createVault(
    String password, {
    String? chaosSuffix,
    List<ChaosStep>? chaosSequence,
    String? vaultId,
  }) async {
    final crypto = CryptoServiceProvider.instance;
    final masterSalt = crypto.generateSalt(length: 32);
    final key = await crypto.deriveKey(password: password, salt: masterSalt);

    _currentVaultId = (vaultId == null || vaultId == 'default') ? null : vaultId;
    _vault = TieredVault(
      slots: [[], [], []],
      slotMap: [Tier.low, Tier.mid, Tier.high],
      tierCfg: [
        TierConfig(salt: crypto.generateSalt(length: 32), unlockHint: ''),
        TierConfig(salt: crypto.generateSalt(length: 32), unlockHint: ''),
        TierConfig(salt: crypto.generateSalt(length: 32), unlockHint: ''),
      ],
      chaos: ChaosEngine(sequence: chaosSequence ?? []),
      masterSalt: masterSalt,
      seedB: crypto.generateSalt(length: 64),
      chaosSuffix: chaosSuffix ?? '',
    );
    _masterKey = key;
    _entries = [];
    _isUnlocked = true;
    _isLoading = false;
    notifyListeners();
    await saveToDisk();
  }

  /// An in-memory-only decoy vault: looks and behaves like a real empty
  /// vault to the UI, but has no master key and is NEVER written to disk.
  /// Used for duress/panic flows and as a safe fallback when a real vault
  /// can't be decrypted — a wrong password must never be able to touch
  /// real vault data on disk, so this constructor deliberately can't.
  void createDecoyVault({String? chaosSuffix, List<ChaosStep>? chaosSequence}) {
    _vault = TieredVault(
      slots: [[], [], []],
      slotMap: [Tier.low, Tier.mid, Tier.high],
      tierCfg: [
        TierConfig(salt: List.filled(32, 0), unlockHint: ''),
        TierConfig(salt: List.filled(32, 0), unlockHint: ''),
        TierConfig(salt: List.filled(32, 0), unlockHint: ''),
      ],
      chaos: ChaosEngine(sequence: chaosSequence ?? []),
      masterSalt: List.filled(32, 0),
      seedB: List.filled(64, 0),
      chaosSuffix: chaosSuffix ?? '',
    );
    _masterKey = null;
    _entries = [];
    _isUnlocked = true;
    _isLoading = false;
    notifyListeners();
  }

  void moveEntryToTier(String entryId, Tier newTier) {
    if (_vault == null) return;
    Entry? found;
    for (var slot in _vault!.slots) {
      final idx = slot.indexWhere((e) => e.id == entryId);
      if (idx >= 0) {
        found = slot.removeAt(idx);
        break;
      }
    }
    if (found == null) return;
    final moved = found.copyWith(tier: newTier);
    final newIdx = newTier.tierIndex;
    if (newIdx >= 0 && newIdx < _vault!.slots.length) {
      _vault!.slots[newIdx].add(moved);
      _entries = _vault!.entriesForTier(_selectedTier);
      notifyListeners();
      saveToDisk();
    }
  }

  // ── Persistence ──────────────────────────────────────────────
  Future<void> _ensureVaultDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final vaultDir = Directory('${dir.path}/vaults');
    if (!await vaultDir.exists()) {
      await vaultDir.create(recursive: true);
    }
  }

  String get _vaultFileName => (_currentVaultId == null || _currentVaultId == 'default') ? 'default.vault.json' : 'vault_$_currentVaultId.vault.json';

  /// Builds a single self-contained backup bundle: the current vault's
  /// JSON plus every attachment's PLAINTEXT bytes, decrypted here while
  /// the vault is genuinely unlocked (this is the only point in the app
  /// where that's possible). The bundle itself is NOT encrypted here —
  /// BackupService wraps it under the seedB-derived key so scheduled
  /// auto-backups can run without prompting for the master password.
  /// Returns null on a decoy/locked vault, same guard as saveToDisk.
  Future<String?> buildBackupBundle() async {
    if (_vault == null || _masterKey == null) return null;
    final attachments = <String, String>{};
    for (final slot in _vault!.slots) {
      for (final entry in slot) {
        for (final att in entry.attachments) {
          final path = att.localPath;
          if (path == null || path.isEmpty || attachments.containsKey(path)) continue;
          final bytes = await AttachmentService.decrypt(encryptedPath: path, masterKey: _masterKey!);
          if (bytes != null) attachments[path] = base64Encode(bytes);
        }
      }
    }
    return jsonEncode({
      'vault_json': _vault!.toJsonString(),
      'attachments': attachments,
      'backup_version': 3,
      'backup_date': DateTime.now().toIso8601String(),
    });
  }

  /// Restores entries + attachments from a bundle built by
  /// [buildBackupBundle]. Requires a real vault to already be unlocked —
  /// this MERGES the restored entries into the currently-open vault
  /// (keeping its master key/salt, not the backup's) rather than
  /// replacing the vault file wholesale, so restoring never requires
  /// knowing the password the backup was originally made under.
  /// Attachments get re-encrypted under THIS session's master key and
  /// written to fresh paths — the backup's original paths belonged to
  /// whatever device made it, not this one.
  Future<bool> restoreFromBackupBundle(String bundleJson) async {
    if (_vault == null || _masterKey == null) return false;
    try {
      final data = jsonDecode(bundleJson) as Map<String, dynamic>;
      final restored = TieredVault.fromJsonString(data['vault_json'] as String);
      final attachmentsB64 = (data['attachments'] as Map<String, dynamic>?) ?? {};
      final crypto = CryptoServiceProvider.instance;
      final dir = await getApplicationDocumentsDirectory();
      final pathRemap = <String, String>{};

      final mergedSlots = <List<Entry>>[];
      for (var t = 0; t < _vault!.slots.length; t++) {
        final current = List<Entry>.from(_vault!.slots[t]);
        final restoredSlot = t < restored.slots.length ? restored.slots[t] : <Entry>[];

        for (final e in restoredSlot) {
          final remapped = <Attachment>[];
          for (final att in e.attachments) {
            final oldPath = att.localPath;
            if (oldPath == null || !attachmentsB64.containsKey(oldPath)) {
              remapped.add(att);
              continue;
            }
            if (!pathRemap.containsKey(oldPath)) {
              final plaintext = base64Decode(attachmentsB64[oldPath] as String);
              final enc = await crypto.encrypt(key: _masterKey!, plaintext: plaintext);
              final attDir = Directory('${dir.path}/attachments/${e.id}');
              if (!await attDir.exists()) await attDir.create(recursive: true);
              final w = BytesBuilder();
              w.add(utf8.encode('MATT'));
              w.addByte(enc['nonce']!.length & 0xFF);
              w.add(enc['nonce']!);
              w.add(enc['ciphertext']!);
              final newFile = File('${attDir.path}/${DateTime.now().microsecondsSinceEpoch}.enc');
              await newFile.writeAsBytes(w.toBytes(), flush: true);
              pathRemap[oldPath] = newFile.path;
            }
            remapped.add(att.copyWith(localPath: pathRemap[oldPath]));
          }
          current.add(e.copyWith(attachments: remapped));
        }
        mergedSlots.add(current);
      }

      _vault = _vault!.copyWith(slots: mergedSlots);
      _entries = _vault!.entriesForTier(_selectedTier);
      notifyListeners();
      await saveToDisk();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Encrypts and writes the current vault to disk. Safe no-op if there's
  /// no vault, or no master key (i.e. the currently-loaded vault is a
  /// decoy) — this single guard is what keeps every CRUD method below
  /// (addEntry, updateEntry, applyChaosAction, etc.) safe to call on a
  /// decoy vault without any of them needing to know that.
  Future<void> saveToDisk() async {
    if (_vault == null || _masterKey == null) return;
    await _ensureVaultDir();
    final crypto = CryptoServiceProvider.instance;
    final plaintext = utf8.encode(_vault!.toJsonString());
    final enc = await crypto.encrypt(key: _masterKey!, plaintext: plaintext);
    final bytes = VaultFormat.build(
      masterSalt: _vault!.masterSalt,
      duress: _duressConfig,
      emergency: _emergencyBlob,
      nonce: enc['nonce']!,
      ciphertext: enc['ciphertext']!,
    );
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/vaults/$_vaultFileName');
    await file.writeAsBytes(bytes, flush: true);

    // Keep the separate decoy store in sync with whatever's currently
    // tagged isDecoy — this is what makes the duress trigger work without
    // needing the real key at the moment it fires (see decoy_vault_sync.dart).
    if (_duressConfig != null) {
      await DecoyVaultSync.syncFromRealVault(
        slots: _vault!.slots,
        duressSalt: _duressConfig!.salt,
        vaultId: _currentVaultId,
      );
    }
  }

  /// Cheap existence check — does NOT read or decrypt anything. Use this
  /// (e.g. at app startup) to decide Setup-vs-Unlock routing without
  /// touching vault contents before a password has been entered.
  Future<bool> vaultFileExists({String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/vaults/$name').exists();
  }

  /// Reads only the file's clear header to check whether the last
  /// characters of [typedInput] match the configured duress suffix. Does
  /// NOT touch the encrypted body, does NOT require the password to be
  /// right or wrong first — this is meant to run before any real unlock
  /// attempt. Returns false (never throws) if there's no vault file or no
  /// duress suffix configured.
  Future<bool> checkDuressSuffix(String typedInput, {String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;
      final bytes = await file.readAsBytes();
      return VaultFormat.matchesDuressSuffix(bytes, typedInput);
    } catch (_) {
      return false;
    }
  }

  /// Executes the duress response. This is a REAL, irreversible deletion
  /// of the current vault file on this device — not a soft-hide, not a
  /// decoy shown only in memory. Believability under coercion depends on
  /// there being nothing left to find; the person's own separately-kept
  /// backup (see backup_service.dart, encrypted under seedB) is the actual
  /// safety net for getting real data back later, once safe.
  ///
  /// Whatever the person tagged isDecoy gets promoted to become the new
  /// primary vault, protected going forward by [typedInput] with the
  /// suffix stripped off — whether that was their real password (now
  /// continuing to work, just without needing the suffix) or something
  /// made up on the spot (now the working password for this device). The
  /// same duress suffix stays configured, so the protection isn't lost
  /// after firing once. Returns false (no changes made) if there's no
  /// vault file or no duress suffix configured to match against.
  Future<bool> triggerDuressWipe(String typedInput, {String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;

      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success || parsed.duress == null) return false;
      if (!await VaultFormat.matchesDuressSuffix(bytes, typedInput)) return false;

      final duress = parsed.duress!;
      if (typedInput.length < duress.suffixLen) return false;
      final suffix = typedInput.substring(typedInput.length - duress.suffixLen);
      final prefix = typedInput.substring(0, typedInput.length - duress.suffixLen);

      final decoyEntries = await DecoyVaultSync.loadDecoyEntries(
        duressSalt: duress.salt,
        vaultId: id,
      );

      await file.delete();
      await _ensureVaultDir();

      final crypto = CryptoServiceProvider.instance;
      final newMasterSalt = crypto.generateSalt(length: 32);
      final newKey = await crypto.deriveKey(password: prefix, salt: newMasterSalt);

      final newVault = TieredVault(
        slots: [<Entry>[], decoyEntries, <Entry>[]],
        slotMap: [Tier.low, Tier.mid, Tier.high],
        tierCfg: [
          TierConfig(salt: crypto.generateSalt(length: 32), unlockHint: ''),
          TierConfig(salt: crypto.generateSalt(length: 32), unlockHint: ''),
          TierConfig(salt: crypto.generateSalt(length: 32), unlockHint: ''),
        ],
        masterSalt: newMasterSalt,
        seedB: crypto.generateSalt(length: 64),
        chaosSuffix: suffix,
      );

      _currentVaultId = id;
      _vault = newVault;
      _masterKey = newKey;
      _duressConfig = duress;
      _selectedTier = Tier.mid;
      _entries = newVault.entriesForTier(_selectedTier);
      _isUnlocked = true;
      _isLoading = false;
      _error = null;
      notifyListeners();

      await saveToDisk();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Shows the pre-configured decoy entries as an in-memory-only view —
  /// used after a plain wrong password once the panic gesture reveals the
  /// UI again. Unlike [triggerDuressWipe], this never touches the real
  /// file: no master key gets set, so [saveToDisk] stays a safe no-op the
  /// whole time this is showing, same guarantee as [createDecoyVault].
  /// Returns false if no duress/decoy setup exists yet — nothing to show.
  Future<bool> showDecoyView({String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;
      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success || parsed.duress == null) return false;

      final decoyEntries = await DecoyVaultSync.loadDecoyEntries(
        duressSalt: parsed.duress!.salt,
        vaultId: id,
      );

      _currentVaultId = id;
      _vault = TieredVault(
        slots: [<Entry>[], decoyEntries, <Entry>[]],
        slotMap: [Tier.low, Tier.mid, Tier.high],
        tierCfg: [
          TierConfig(salt: List.filled(32, 0), unlockHint: ''),
          TierConfig(salt: List.filled(32, 0), unlockHint: ''),
          TierConfig(salt: List.filled(32, 0), unlockHint: ''),
        ],
        masterSalt: List.filled(32, 0),
        seedB: List.filled(64, 0),
      );
      _masterKey = null;
      _selectedTier = Tier.mid;
      _entries = _vault!.entriesForTier(_selectedTier);
      _isUnlocked = true;
      _isLoading = false;
      _error = null;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sets (or clears, with an empty [suffix]) the duress suffix for the
  /// currently-open real vault and persists it. Requires a real vault to
  /// be unlocked — configuring this on a decoy would silently do nothing
  /// useful, so it's guarded the same way [saveToDisk] is.
  Future<void> configureDuressSuffix(String suffix) async {
    if (_vault == null || _masterKey == null) return;
    if (suffix.isEmpty) {
      _duressConfig = null;
      _vault = _vault!.copyWith(chaosSuffix: '');
    } else {
      final crypto = CryptoServiceProvider.instance;
      final salt = crypto.generateSalt(length: 16);
      final hash = await crypto.sha256([...salt, ...suffix.codeUnits]);
      _duressConfig = DuressConfig(suffixLen: suffix.length, salt: salt, hash: hash);
      // Kept in the encrypted body (never the clear header) so it's
      // retrievable in plaintext on every future real unlock — needed to
      // re-sync the decoy store on save. See decoy_vault_sync.dart for why
      // a hash alone (what the header carries) isn't enough for that.
      _vault = _vault!.copyWith(chaosSuffix: suffix);
    }
    await saveToDisk();
  }

  bool get hasDuressSuffixConfigured => _duressConfig != null;

  /// Sets up (or replaces) emergency recovery for the currently-unlocked
  /// real vault. Returns the share strings to show the user exactly
  /// once — this app never persists them anywhere; losing them below
  /// [threshold] copies means emergency recovery becomes unavailable
  /// again until this is run once more. Requires a real vault.
  Future<List<String>?> setupEmergencyAccess({int threshold = 2, int total = 3}) async {
    if (_vault == null || _masterKey == null) return null;
    if (threshold < 2 || total < threshold || total > 10) return null;
    final result = await EmergencyBlob.create(masterKey: _masterKey!, threshold: threshold, total: total);
    _emergencyBlob = result.blob;
    await saveToDisk();
    return result.shares;
  }

  /// Clears emergency recovery for the currently-unlocked real vault.
  Future<void> clearEmergencyAccess() async {
    if (_vault == null || _masterKey == null) return;
    _emergencyBlob = null;
    await saveToDisk();
  }

  /// Cheap pre-auth check — reads only the file's clear header, same
  /// pattern as vaultFileExists/checkDuressSuffix. Returns
  /// (configured: false) rather than throwing if there's no vault file.
  Future<({bool configured, int? threshold, int? total})> emergencyAccessStatus({String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return (configured: false, threshold: null, total: null);
      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success || parsed.emergency == null) {
        return (configured: false, threshold: null, total: null);
      }
      return (configured: true, threshold: parsed.emergency!.threshold, total: parsed.emergency!.total);
    } catch (_) {
      return (configured: false, threshold: null, total: null);
    }
  }

  /// Recovers a vault using emergency shares, WITHOUT knowing the master
  /// password — matches the desktop app's recover_vault_with_shares
  /// exactly: on success, the vault is re-keyed under [newPassword], the
  /// emergency blob is consumed (one-time use — setupEmergencyAccess must
  /// be run again to re-enable it), and the auth chain resets to just the
  /// new password (any PIN/security-question steps the person can no
  /// longer prove are dropped, same reasoning as the desktop app).
  /// Returns false — no changes made — if the shares are wrong,
  /// insufficient, or there's no emergency access configured.
  Future<bool> recoverWithShares(List<String> shareStrings, String newPassword, {String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;

      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success || parsed.emergency == null) return false;

      final oldMasterKey = await parsed.emergency!.verifyAndRecover(shareStrings);
      if (oldMasterKey == null) return false;

      final plaintext = await CryptoServiceProvider.instance.decrypt(
        key: oldMasterKey,
        nonce: parsed.nonce,
        ciphertext: parsed.ciphertext,
      );
      final recoveredVault = TieredVault.fromJsonString(utf8.decode(plaintext));

      final crypto = CryptoServiceProvider.instance;
      final newMasterSalt = crypto.generateSalt(length: 32);
      final newKey = await crypto.deriveKey(password: newPassword, salt: newMasterSalt);

      _currentVaultId = id;
      _vault = recoveredVault.copyWith(
        masterSalt: newMasterSalt,
        authChain: const AuthChain(steps: []), // dropped — see doc comment above
        passwordSalt: const [],
        passwordHash: const [],
      );
      _masterKey = newKey;
      _duressConfig = null; // the old duress suffix hash was tied to the old key's derivation context; require re-setup
      _emergencyBlob = null; // one-time use, consumed
      _selectedTier = Tier.mid;
      _entries = _vault!.entriesForTier(_selectedTier);
      _isUnlocked = true;
      _isLoading = false;
      _error = null;
      notifyListeners();

      await saveToDisk();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sets up (or replaces) the multi-layer "forgot password" system for
  /// the currently-unlocked real vault. Each [layerInputs] entry becomes
  /// one gated share — see recovery_layers.dart for the full design.
  /// Requires a real vault.
  Future<bool> setupRecoveryLayers({
    required List<({RecoveryLayerType type, String prompt, String answer})> layerInputs,
    required int threshold,
  }) async {
    if (_vault == null || _masterKey == null) return false;
    try {
      final blob = await RecoveryLayerBlob.create(
        masterKey: _masterKey!,
        layerInputs: layerInputs,
        threshold: threshold,
      );
      await RecoveryLayerStore.save(blob, vaultId: _currentVaultId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearRecoveryLayers() async {
    await RecoveryLayerStore.clear(vaultId: _currentVaultId);
  }

  /// Cheap pre-auth check — the whole point of this feature is it has to
  /// work without a password, so this never requires an unlocked vault.
  Future<RecoveryLayerBlob?> loadRecoveryLayers({String? vaultId}) {
    return RecoveryLayerStore.load(vaultId: vaultId);
  }

  /// Attempts recovery from typed answers. On success, re-keys the vault
  /// under [newPassword] and resets the auth chain — same reasoning as
  /// recoverWithShares: whatever PIN/security-question steps existed,
  /// the person recovering can no longer prove they know, so they're
  /// dropped rather than left as a stale, now-unprovable gate. Consumes
  /// the recovery-layer configuration (one-time use, matching every
  /// other recovery path here) — needs setting up again afterward.
  Future<bool> recoverWithLayers(Map<String, String> answers, String newPassword, {String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
    try {
      final blob = await RecoveryLayerStore.load(vaultId: id);
      if (blob == null) return false;

      final oldMasterKey = await blob.tryRecover(answers);
      if (oldMasterKey == null) return false;

      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;
      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success) return false;

      final plaintext = await CryptoServiceProvider.instance.decrypt(
        key: oldMasterKey,
        nonce: parsed.nonce,
        ciphertext: parsed.ciphertext,
      );
      final recoveredVault = TieredVault.fromJsonString(utf8.decode(plaintext));

      final crypto = CryptoServiceProvider.instance;
      final newMasterSalt = crypto.generateSalt(length: 32);
      final newKey = await crypto.deriveKey(password: newPassword, salt: newMasterSalt);

      _currentVaultId = id;
      _vault = recoveredVault.copyWith(
        masterSalt: newMasterSalt,
        authChain: const AuthChain(steps: []),
        passwordSalt: const [],
        passwordHash: const [],
      );
      _masterKey = newKey;
      _duressConfig = null;
      _emergencyBlob = null;
      _selectedTier = Tier.mid;
      _entries = _vault!.entriesForTier(_selectedTier);
      _isUnlocked = true;
      _isLoading = false;
      _error = null;
      notifyListeners();

      await saveToDisk();
      await RecoveryLayerStore.clear(vaultId: id);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Attempts to decrypt and load the vault at [vaultId] (or the default
  /// vault) using [password]. On success, the vault is decrypted into
  /// memory and the derived key stays resident for the session. On
  /// failure — wrong password, missing file, or corrupt data — returns
  /// false and NEVER modifies anything, in memory or on disk.
  Future<bool> unlock(String password, {String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    // Never leave a previous attempt's explanation attached to this one.
    _error = null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;

      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success) {
        // A file that can't even be framed is not a wrong password --
        // answering "Invalid password" here left people retyping a
        // correct password forever, with no hint that the file itself is
        // the problem. The unlock screen shows this instead, right next
        // to the only thing that can fix it (Reset vault).
        _error = 'This vault file is damaged or from an older version and '
            'cannot be opened. Use "Reset vault" to start a new one.';
        notifyListeners();
        return false;
      }
      _error = null;

      final crypto = CryptoServiceProvider.instance;
      final key = await crypto.deriveKey(password: password, salt: parsed.masterSalt);
      final plaintext = await crypto.decrypt(
        key: key,
        nonce: parsed.nonce,
        ciphertext: parsed.ciphertext,
      );

      final vault = TieredVault.fromJsonString(utf8.decode(plaintext));
      _currentVaultId = id;
      _vault = vault;
      _masterKey = key;
      _duressConfig = parsed.duress;
      _emergencyBlob = parsed.emergency;
      _entries = vault.entriesForTier(_selectedTier);
      _isUnlocked = true;
      _isLoading = false;
      _error = null;
      notifyListeners();
      return true;
    } catch (_) {
      // Wrong password (AEAD auth failure), corrupt file, anything —
      // all collapse to "couldn't unlock". No partial state, ever.
      return false;
    }
  }

  /// Verifies [password] against the given vault's file WITHOUT touching
  /// any provider state (no switch of the active vault, no session
  /// change) — unlike [unlock], which is a real session change and would
  /// have the surprising side effect of silently swapping the caller out
  /// of whatever vault they currently have open. Exists specifically for
  /// "prove you can unlock this before we let you delete it" checks,
  /// where the vault being verified may not be the one currently active.
  Future<bool> verifyVaultPassword(String password, {String? vaultId}) async {
    final id = vaultId == 'default' ? null : vaultId;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;

      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success) return false;

      final crypto = CryptoServiceProvider.instance;
      final key = await crypto.deriveKey(password: password, salt: parsed.masterSalt);
      // Decrypting successfully (AEAD auth tag verifies) IS the proof of a
      // correct password; the plaintext itself is discarded immediately,
      // never assigned to any field here.
      await crypto.decrypt(
        key: key,
        nonce: parsed.nonce,
        ciphertext: parsed.ciphertext,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Re-reads the currently-unlocked vault's file from disk using the
  /// master key already resident in memory. Used for switching between
  /// family vaults that share the same master password within one
  /// unlocked session. Returns false (without touching state) if there's
  /// no key resident to decrypt with — call [unlock] first.
  Future<bool> loadFromDisk({String? vaultId}) async {
    if (_masterKey == null) return false;
    final id = vaultId == 'default' ? null : vaultId;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final name = id == null ? 'default.vault.json' : 'vault_$id.vault.json';
      final file = File('${dir.path}/vaults/$name');
      if (!await file.exists()) return false;

      final bytes = await file.readAsBytes();
      final parsed = VaultFormat.parse(bytes);
      if (!parsed.success) return false;

      final crypto = CryptoServiceProvider.instance;
      final plaintext = await crypto.decrypt(
        key: _masterKey!,
        nonce: parsed.nonce,
        ciphertext: parsed.ciphertext,
      );

      _currentVaultId = id;
      _vault = TieredVault.fromJsonString(utf8.decode(plaintext));
      _duressConfig = parsed.duress;
      _emergencyBlob = parsed.emergency;
      _entries = _vault!.entriesForTier(_selectedTier);
      _isUnlocked = true;
      _isLoading = false;
      _error = null;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteFromDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/$_vaultFileName');
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  // ── Family vault switching ───────────────────────────────────
  String? _currentVaultId;

  String? get currentVaultId => _currentVaultId;

  /// Registry-backed family-vault listing — each entry is a completely
  /// independent, separately-password-protected vault (see
  /// vault_registry.dart's doc comment for the full security-boundary
  /// explanation, ported from the desktop app's vault_registry.rs).
  /// Always includes the default vault if its file exists, even on a
  /// fresh install predating Family Mode.
  Future<VaultRegistry> loadVaultRegistry() async {
    final registry = await VaultRegistry.load();
    final changed = await registry.ensureDefaultRegistered();
    if (changed) await registry.save();
    return registry;
  }

  /// Registers AND creates a brand-new family vault, protected by its own
  /// [password] — never the currently-open vault's key. This is the only
  /// correct way to add a family vault; there is no "create with no
  /// password" or "share the current session's key" path, matching the
  /// desktop app's design exactly.
  Future<VaultMeta> createFamilyVault(String name, String password, {String color = '#d4b26a'}) async {
    final registry = await loadVaultRegistry();
    final meta = registry.add(name, color);
    await registry.save();

    // Save/restore whatever vault is currently open — creating a new
    // family vault shouldn't disturb the caller's current session.
    final savedVault = _vault;
    final savedKey = _masterKey;
    final savedId = _currentVaultId;

    await createVault(password, vaultId: meta.vaultId);

    _vault = savedVault;
    _masterKey = savedKey;
    _currentVaultId = savedId;
    notifyListeners();
    return meta;
  }

  Future<bool> deleteVaultFromDisk(String vaultId) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/vaults/${_vaultIdToFileName(vaultId)}');

      // Delete the actual file BEFORE touching the registry, and only
      // proceed to update the registry if that succeeds. A vault slot can
      // exist in the registry with no file yet (creation interrupted), so
      // a missing file is fine -- but if the file exists and deletion
      // genuinely throws (permissions, file in use, etc.), stop here and
      // leave the registry untouched. The previous version removed the
      // registry entry first regardless of what happened to the file, so
      // a failed deletion could silently orphan the encrypted file on
      // disk while the vault still disappeared from the picker list --
      // same bug independently present in the Rust desktop version's
      // delete_vault, fixed there this session too.
      if (await file.exists()) {
        await file.delete();
      }

      final registry = await loadVaultRegistry();
      registry.remove(vaultId);
      await registry.save();

      // If the vault being deleted is the one currently resident in memory
      // (decrypted contents + derived master key), scrub that state now.
      // The UI navigates to the unlock screen after a delete like this, but
      // navigation alone doesn't clear provider state -- without this, the
      // deleted vault's plaintext entries and master key would stay live
      // in memory indefinitely, with nothing forcing them out until some
      // unrelated action happens to call lock() later.
      final normalizedCurrent = _currentVaultId ?? 'default';
      if (vaultId == normalizedCurrent) {
        lock();
      }

      return true;
    } catch (_) {
      return false;
    }
  }

  /// Updates only the DISPLAY NAME in the registry — the underlying file
  /// id never changes, so this can't collide with the slugify/uniqueness
  /// logic in VaultRegistry.add and never risks losing track of a vault
  /// file the way a raw filesystem rename could.
  Future<bool> renameFamilyVault(String vaultId, String newName) async {
    final registry = await loadVaultRegistry();
    final ok = registry.rename(vaultId, newName);
    if (ok) await registry.save();
    return ok;
  }

  String _vaultIdToFileName(String id) => id == 'default' ? 'default.vault.json' : 'vault_$id.vault.json';

  Future<List<String>> listVaultIds() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final vaultDir = Directory('${dir.path}/vaults');
      if (!await vaultDir.exists()) return ['default'];
      final ids = vaultDir.listSync().whereType<File>().map((f) {
        final name = f.uri.pathSegments.last;
        if (name == 'default.vault.json') return 'default';
        if (name.endsWith('.vault.json')) {
          return name.substring(0, name.length - '.vault.json'.length).replaceFirst('vault_', '');
        }
        return null;
      }).where((id) => id != null).cast<String>().toSet().toList();
      if (ids.isEmpty) return ['default'];
      return ids;
    } catch (_) {
      return ['default'];
    }
  }

  void addEntry(Entry entry) {
    if (_vault == null) return;
    final idx = entry.tier.tierIndex;
    if (idx >= 0 && idx < _vault!.slots.length) {
      _vault!.slots[idx].add(entry);
      if (_selectedTier == entry.tier) {
        _entries = _vault!.entriesForTier(_selectedTier);
      }
      notifyListeners();
      saveToDisk();
    }
  }

  void updateEntry(Entry entry) {
    if (_vault == null) return;
    final idx = entry.tier.tierIndex;
    if (idx >= 0 && idx < _vault!.slots.length) {
      final slot = _vault!.slots[idx];
      final existingIdx = slot.indexWhere((e) => e.id == entry.id);
      if (existingIdx >= 0) {
        slot[existingIdx] = entry;
        if (_selectedTier == entry.tier) {
          _entries = _vault!.entriesForTier(_selectedTier);
        }
        notifyListeners();
        saveToDisk();
      }
    }
  }

  void softDeleteEntry(Entry entry) {
    if (_vault == null) return;
    final deleted = entry.copyWith(deletedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000);
    for (var slot in _vault!.slots) {
      slot.removeWhere((e) => e.id == entry.id);
    }
    _trash.add(deleted);
    _entries = _vault!.entriesForTier(_selectedTier);
    notifyListeners();
    saveToDisk();
  }

  void restoreFromTrash(String id) {
    final idx = _trash.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final entry = _trash.removeAt(idx).copyWith(deletedAt: null);
    final slotIdx = entry.tier.tierIndex;
    if (_vault != null && slotIdx >= 0 && slotIdx < _vault!.slots.length) {
      _vault!.slots[slotIdx].add(entry);
      _entries = _vault!.entriesForTier(_selectedTier);
    }
    notifyListeners();
    saveToDisk();
  }

  void permanentDelete(String id) {
    _trash.removeWhere((e) => e.id == id);
    notifyListeners();
  }

  void emptyTrash() {
    _trash.clear();
    notifyListeners();
  }

  void deleteEntry(String id) {
    if (_vault == null) return;
    for (var slot in _vault!.slots) {
      slot.removeWhere((e) => e.id == id);
    }
    _entries = _vault!.entriesForTier(_selectedTier);
    notifyListeners();
    saveToDisk();
  }

  // Travel mode
  /// Turns Travel Mode ON for real: swaps in the pre-configured decoy
  /// entries via the same path the wrong-password panic flow already
  /// uses, discarding the resident master key in the process -- there's
  /// no way back to real data without a genuine re-unlock (see
  /// [exitTravelMode]). Returns false (does nothing) if no duress/decoy
  /// setup exists for this vault, so the caller can tell the person
  /// travel mode isn't configured yet instead of silently no-opping.
  Future<bool> enterTravelMode() async {
    if (_vault == null || _travelMode) return false;
    final shown = await showDecoyView(vaultId: _currentVaultId);
    if (shown) {
      _travelMode = true;
      notifyListeners();
    }
    return shown;
  }

  /// Travel Mode can't be turned back off by itself -- entering it
  /// already discarded the real master key, so there's no real data
  /// left resident to restore. This clears local state and fully locks
  /// (reusing [lock], the same thing a normal app lock does); the
  /// caller (UI) is responsible for then routing to the real unlock
  /// screen so the person re-authenticates with their actual password.
  void exitTravelMode() {
    lock();
  }

  void _reassignEntryTiers() {
    if (_vault == null) return;
    final tierMap = [Tier.low, Tier.mid, Tier.high];
    for (var i = 0; i < _vault!.slots.length && i < tierMap.length; i++) {
      _vault!.slots[i] = _vault!.slots[i].map((e) => e.tier == tierMap[i] ? e : e.copyWith(tier: tierMap[i])).toList();
    }
  }

  // Chaos swap tiers
  void swapTierContents(Tier t1, Tier t2) {
    if (_vault == null) return;
    final i1 = t1.tierIndex;
    final i2 = t2.tierIndex;
    if (i1 < 0 || i1 >= _vault!.slots.length || i2 < 0 || i2 >= _vault!.slots.length) return;
    final tmp = _vault!.slots[i1];
    _vault!.slots[i1] = _vault!.slots[i2];
    _vault!.slots[i2] = tmp;
    _reassignEntryTiers();
    _entries = _vault!.entriesForTier(_selectedTier);
    notifyListeners();
    saveToDisk();
  }

  void rotateTiers() {
    if (_vault == null || _vault!.slots.length < 3) return;
    final tmp = _vault!.slots[0];
    _vault!.slots[0] = _vault!.slots[1];
    _vault!.slots[1] = _vault!.slots[2];
    _vault!.slots[2] = tmp;
    _reassignEntryTiers();
    _entries = _vault!.entriesForTier(_selectedTier);
    notifyListeners();
    saveToDisk();
  }

  void applyChaosAction(ChaosStep step) {
    if (_vault == null) return;
    switch (step) {
      case ChaosStep.wipeLow:
        _vault!.slots[0].clear();
        break;
      case ChaosStep.wipeMid:
        _vault!.slots[1].clear();
        break;
      case ChaosStep.wipeHigh:
        _vault!.slots[2].clear();
        break;
      case ChaosStep.swapHighLow:
        final tmp = _vault!.slots[2];
        _vault!.slots[2] = _vault!.slots[0];
        _vault!.slots[0] = tmp;
        break;
      case ChaosStep.swapHighMid:
        final tmp = _vault!.slots[2];
        _vault!.slots[2] = _vault!.slots[1];
        _vault!.slots[1] = tmp;
        break;
      case ChaosStep.swapLowMid:
        final tmp = _vault!.slots[0];
        _vault!.slots[0] = _vault!.slots[1];
        _vault!.slots[1] = tmp;
        break;
      default:
        break;
    }
    if (step.name.startsWith('swap')) {
      _reassignEntryTiers();
    }
    _entries = _vault!.entriesForTier(_selectedTier);
    notifyListeners();
    saveToDisk();
  }

  void applyAllChaosActions(List<ChaosStep> steps) {
    for (final step in steps) {
      applyChaosAction(step);
    }
  }

  Tier? selectedTierAfterChaos(ChaosStep step) {
    return switch (step) {
      ChaosStep.unlockLow => Tier.low,
      ChaosStep.unlockMid => Tier.mid,
      ChaosStep.unlockHigh => Tier.high,
      ChaosStep.swapHighLow => Tier.high,
      ChaosStep.swapHighMid => Tier.high,
      ChaosStep.swapLowMid => Tier.low,
      _ => null,
    };
  }

  void purgeAllEntries() {
    if (_vault == null) return;
    for (var i = 0; i < _vault!.slots.length; i++) {
      _vault!.slots[i].clear();
    }
    _entries = [];
    notifyListeners();
    saveToDisk();
  }

  /// Factory reset — deletes the vault and every trace of it on this
  /// device, then puts the provider back into a first-launch state so the
  /// Setup screen can create a brand-new vault. Ported from the desktop
  /// app's File -> Factory Reset (src/components/FactoryResetConfirm.tsx +
  /// the `factory_reset` command), same scope: vault files, decoy shadow,
  /// recovery layers, attachments, sync queues/identities, and the backup
  /// schedule. Theme preferences are kept, exactly as the desktop app
  /// keeps them.
  ///
  /// Deliberately does NOT require unlocking. This is the last-resort
  /// path for a vault whose password is gone or whose file can no longer
  /// be opened at all — requiring the password here would mean the app
  /// could never be made usable again, which is the flaw this fixes.
  ///
  /// Encrypted backup files already written to shared storage are left
  /// alone: they are the person's own offline copy and can only be
  /// opened with the old Seed B, so they are not a leak and deleting them
  /// would destroy the only thing that might still hold the data.
  Future<void> factoryReset() async {
    // Stop the auto-backup timer first so it can't re-create
    // backup_config.json behind us mid-delete.
    try {
      await BackupService.instance.setEnabled(false);
    } catch (_) {}

    try {
      final dir = await getApplicationDocumentsDirectory();
      for (final name in const ['vaults', 'attachments', 'sync']) {
        final sub = Directory('${dir.path}/$name');
        if (await sub.exists()) await sub.delete(recursive: true);
      }
      final backupConfig = File('${dir.path}/backup_config.json');
      if (await backupConfig.exists()) await backupConfig.delete();
    } catch (_) {
      // Best-effort: even if a file is locked by the OS, the in-memory
      // state below is still cleared, so the app returns to Setup.
    }

    _vault = null;
    _masterKey = null;
    _entries = [];
    _trash.clear();
    _currentVaultId = null;
    _duressConfig = null;
    _emergencyBlob = null;
    _selectedTier = Tier.mid;
    _isUnlocked = false;
    _isLoading = false;
    _travelMode = false;
    _error = null;
    notifyListeners();
  }

  /// Check if current time is within the daily time window for a tier.
  /// Returns true if no time window is set or current time is within window.
  bool isTierTimeWindowActive(Tier tier) {
    if (_vault == null) return true;
    final idx = tier.tierIndex;
    if (idx < 0 || idx >= _vault!.accessPolicy.tiers.length) return true;
    final tw = _vault!.accessPolicy.tiers[idx].timeWindow;
    if (tw == null) return true;
    final now = DateTime.now();
    final currentMinute = now.hour * 60 + now.minute;
    if (tw.startMinute <= tw.endMinute) {
      return currentMinute >= tw.startMinute && currentMinute <= tw.endMinute;
    }
    return currentMinute >= tw.startMinute || currentMinute <= tw.endMinute;
  }

  // --- Tier quick-PIN lock -------------------------------------------
  // A UI-level re-auth gate per security tier -- see tier_lock.dart for
  // why this hashes the PIN through the slow PBKDF2 path instead of a
  // bare salted hash. Configuring/clearing a PIN persists inside the
  // encrypted vault body (accessPolicy), same trust boundary as any
  // entry; whether it's currently satisfied for THIS session lives only
  // in [_unlockedTiers], in memory.

  TierPolicy? _policyFor(Tier tier) {
    if (_vault == null) return null;
    final idx = tier.tierIndex;
    final tiers = _vault!.accessPolicy.tiers;
    if (idx < 0 || idx >= tiers.length) return null;
    return tiers[idx];
  }

  bool tierHasPin(Tier tier) => _policyFor(tier)?.pinHash != null;

  /// Read-only access to a tier's full policy (time window, remember
  /// flag, etc.) for UI that needs more than the individual getters
  /// below provide -- e.g. rendering the configured time window.
  TierPolicy? tierPolicy(Tier tier) => _policyFor(tier);

  bool tierRemembersSession(Tier tier) =>
      _policyFor(tier)?.rememberForSession ?? false;

  /// Whether opening [tier] right now should show the PIN prompt first.
  /// False when no PIN is configured, or when it's already been entered
  /// this session AND the tier is set to remember.
  bool tierNeedsPinPrompt(Tier tier) {
    if (!tierHasPin(tier)) return false;
    if (_unlockedTiers.contains(tier) && tierRemembersSession(tier)) {
      return false;
    }
    return true;
  }

  /// Verifies [pin] against [tier]'s configured PIN. On success, marks
  /// the tier unlocked for this session (actual re-prompt behavior still
  /// depends on that tier's `rememberForSession` setting).
  Future<bool> verifyTierPin(Tier tier, String pin) async {
    final policy = _policyFor(tier);
    if (policy == null) return false;
    final ok = await TierLock.verify(policy: policy, pin: pin);
    if (ok) {
      _unlockedTiers.add(tier);
      notifyListeners();
    }
    return ok;
  }

  /// Sets or replaces [tier]'s quick-PIN. Requires the vault to be
  /// unlocked (accessPolicy lives inside the encrypted vault body).
  /// Setting your own PIN counts as already-authenticated for it this
  /// session, so the person isn't immediately re-prompted for what they
  /// just typed.
  Future<void> setTierPin(
    Tier tier,
    String pin, {
    bool rememberForSession = false,
  }) async {
    if (_vault == null || _masterKey == null) return;
    final idx = tier.tierIndex;
    final current = _policyFor(tier) ?? const TierPolicy();
    final hashed = await TierLock.hashPin(
      current: current.copyWith(rememberForSession: rememberForSession),
      pin: pin,
    );
    _vault = _vault!.copyWith(
      accessPolicy: _vault!.accessPolicy.withTierAt(idx, hashed),
    );
    _unlockedTiers.add(tier);
    notifyListeners();
    await saveToDisk();
  }

  /// Removes [tier]'s PIN requirement entirely. The caller (UI) is
  /// responsible for re-verifying the existing PIN before calling this --
  /// this method itself performs no check, so it must never be wired to
  /// something reachable without one.
  Future<void> clearTierPin(Tier tier) async {
    if (_vault == null || _masterKey == null) return;
    final current = _policyFor(tier);
    if (current == null) return;
    final idx = tier.tierIndex;
    _vault = _vault!.copyWith(
      accessPolicy: _vault!.accessPolicy.withTierAt(
        idx,
        current.copyWith(clearPin: true),
      ),
    );
    _unlockedTiers.remove(tier);
    notifyListeners();
    await saveToDisk();
  }

  /// Updates only [tier]'s "remember for session" preference, leaving any
  /// configured PIN untouched. Separate from [setTierPin] so toggling this
  /// doesn't require re-entering the PIN.
  Future<void> setTierRememberForSession(Tier tier, bool remember) async {
    if (_vault == null || _masterKey == null) return;
    final current = _policyFor(tier);
    if (current == null) return;
    final idx = tier.tierIndex;
    _vault = _vault!.copyWith(
      accessPolicy: _vault!.accessPolicy.withTierAt(
        idx,
        current.copyWith(rememberForSession: remember),
      ),
    );
    notifyListeners();
    await saveToDisk();
  }

  /// Sets (or clears, passing null) [tier]'s daily access time window.
  Future<void> setTierTimeWindow(Tier tier, TimeWindow? window) async {
    if (_vault == null || _masterKey == null) return;
    final idx = tier.tierIndex;
    final current = _policyFor(tier) ?? const TierPolicy();
    _vault = _vault!.copyWith(
      accessPolicy: _vault!.accessPolicy.withTierAt(
        idx,
        current.copyWith(timeWindow: window, clearTimeWindow: window == null),
      ),
    );
    notifyListeners();
    await saveToDisk();
  }

  void lock() {
    _isUnlocked = false;
    _vault = null;
    _entries = [];
    _currentVaultId = null;
    _masterKey = null;
    _unlockedTiers.clear();
    // Travel Mode describes "currently showing decoys by choice" -- once
    // locked, the next unlock decides fresh (real password vs. duress
    // suffix vs. wrong password) what to show, so the flag can't still
    // apply. Every lock() caller gets this for free, not just
    // exitTravelMode()'s explicit path.
    _travelMode = false;
    notifyListeners();
  }

  void setError(String msg) {
    _error = msg;
    _isLoading = false;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  List<Entry> search(String query) {
    if (query.isEmpty) return _entries;
    final q = query.toLowerCase();
    return allEntries.where((e) {
      return e.title.toLowerCase().contains(q) ||
          e.username.toLowerCase().contains(q) ||
          e.url.toLowerCase().contains(q) ||
          e.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  // Favorites
  List<Entry> get favorites => allEntries.where((e) => e.favorite).toList();

  void toggleFavorite(String id) {
    for (var slot in _vault?.slots ?? []) {
      final idx = slot.indexWhere((e) => e.id == id);
      if (idx >= 0) {
        slot[idx] = _toggle(slot[idx]);
        _entries = _vault!.entriesForTier(_selectedTier);
        notifyListeners();
        saveToDisk();
        return;
      }
    }
  }

  Entry _toggle(Entry e) => Entry(
    id: e.id,
    tier: e.tier,
    entryKind: e.entryKind,
    title: e.title,
    username: e.username,
    password: e.password,
    url: e.url,
    emoji: e.emoji,
    bgColor: e.bgColor,
    iconUrl: e.iconUrl,
    folderId: e.folderId,
    totpSecret: e.totpSecret,
    totpConfig: e.totpConfig,
    notes: e.notes,
    tags: e.tags,
    customFields: e.customFields,
    attachments: e.attachments,
    favorite: !e.favorite,
    createdAt: e.createdAt,
    updatedAt: e.updatedAt,
    passwordChangedAt: e.passwordChangedAt,
    expiryDays: e.expiryDays,
    breachCheckedAt: e.breachCheckedAt,
    breachStatus: e.breachStatus,
    deletedAt: e.deletedAt,
    history: e.history,
  );

  // Entry history
  void addHistoryRecord(String entryId, HistoryRecord record) {
    for (var slot in _vault?.slots ?? []) {
      final idx = slot.indexWhere((e) => e.id == entryId);
      if (idx >= 0) {
        final e = slot[idx];
        slot[idx] = Entry(
          id: e.id,
          tier: e.tier,
          entryKind: e.entryKind,
          title: e.title,
          username: e.username,
          password: e.password,
          url: e.url,
          iconUrl: e.iconUrl,
          folderId: e.folderId,
          totpSecret: e.totpSecret,
          totpConfig: e.totpConfig,
          notes: e.notes,
          tags: e.tags,
          customFields: e.customFields,
          attachments: e.attachments,
          favorite: e.favorite,
          createdAt: e.createdAt,
          updatedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          passwordChangedAt: e.passwordChangedAt,
          expiryDays: e.expiryDays,
          breachCheckedAt: e.breachCheckedAt,
          breachStatus: e.breachStatus,
          deletedAt: e.deletedAt,
          history: [...e.history, record],
        );
        _entries = _vault!.entriesForTier(_selectedTier);
        notifyListeners();
        saveToDisk();
        return;
      }
    }
  }

  void rekeyVault(List<int> newSeedB) {
    if (_vault == null) return;
    _vault = TieredVault(
      slots: _vault!.slots,
      slotMap: _vault!.slotMap,
      tierCfg: _vault!.tierCfg,
      chaos: _vault!.chaos,
      masterSalt: _vault!.masterSalt,
      authChain: _vault!.authChain,
      emergencyBlob: _vault!.emergencyBlob,
      seedB: newSeedB,
      accessPolicy: _vault!.accessPolicy,
    );
    notifyListeners();
    saveToDisk();
  }
}
