import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import '../crypto/crypto_service_provider.dart';
import 'storage_helper.dart';

class BackupConfig {
  bool enabled;
  int intervalMinutes;
  String? lastBackupPath;

  BackupConfig({this.enabled = false, this.intervalMinutes = 1440, this.lastBackupPath});

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'interval_minutes': intervalMinutes,
        'last_backup_path': lastBackupPath,
      };

  factory BackupConfig.fromJson(Map<String, dynamic> json) => BackupConfig(
        enabled: json['enabled'] as bool? ?? false,
        intervalMinutes: json['interval_minutes'] as int? ?? 1440,
        lastBackupPath: json['last_backup_path'] as String?,
      );
}

class BackupService {
  static final BackupService instance = BackupService._();
  BackupService._();

  Timer? _timer;
  BackupConfig _config = BackupConfig();

  /// Returns the current vault JSON plus its seedB (the 512-bit seed
  /// dedicated to backup encryption — see TieredVault.seedB) — or null if
  /// there's nothing real to back up right now (locked / decoy vault).
  ({String json, List<int> seedB})? Function()? _vaultSnapshotProvider;

  BackupConfig get config => _config;

  void setVaultSnapshotProvider(({String json, List<int> seedB})? Function() provider) {
    _vaultSnapshotProvider = provider;
  }

  Future<void> loadConfig() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/backup_config.json');
    if (await file.exists()) {
      try {
        final data = jsonDecode(await file.readAsString());
        _config = BackupConfig.fromJson(data as Map<String, dynamic>);
      } catch (_) {
        _config = BackupConfig();
      }
    }
    if (_config.enabled) {
      _startTimer();
    }
  }

  Future<void> _saveConfig() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/backup_config.json');
    await file.writeAsString(jsonEncode(_config.toJson()));
  }

  Future<void> setEnabled(bool v) async {
    _config.enabled = v;
    await _saveConfig();
    if (v) {
      _startTimer();
    } else {
      _stopTimer();
    }
  }

  Future<void> setInterval(int minutes) async {
    _config.intervalMinutes = minutes;
    await _saveConfig();
    if (_timer != null) {
      _stopTimer();
      _startTimer();
    }
  }

  void _startTimer() {
    _stopTimer();
    _timer = Timer.periodic(Duration(minutes: _config.intervalMinutes), (_) {
      _performAutoBackup();
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _performAutoBackup() async {
    if (_vaultSnapshotProvider == null) return;
    final snapshot = _vaultSnapshotProvider!();
    if (snapshot == null || snapshot.json.isEmpty) return;
    await saveBackup(snapshot.json, snapshot.seedB);
  }

  /// Encrypts [vaultJson] with a key derived from [seedB] (the vault's
  /// dedicated backup seed — never the master password) before writing to
  /// public storage. Backups previously went out as raw JSON to the most
  /// exposed location on the device; that's fixed here, not just moved.
  Future<String> saveBackup(String vaultJson, List<int> seedB) async {
    final dirPath = await getPublicStorageDir();
    final dir = Directory(dirPath);
    if (!await dir.exists()) await dir.create(recursive: true);

    final crypto = CryptoServiceProvider.instance;
    final key = await crypto.sha256(seedB); // 32-byte AES-256 key, domain-separated from the master key
    final enc = await crypto.encrypt(key: key, plaintext: utf8.encode(vaultJson));
    final bytes = _buildBackupFile(nonce: enc['nonce']!, ciphertext: enc['ciphertext']!);

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final path = '$dirPath/backup_vault_$timestamp.mbak';
    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    _config.lastBackupPath = path;
    await _saveConfig();
    return path;
  }

  /// Decrypts a backup written by [saveBackup]. [seedB] must be the same
  /// seed that was active on the vault at backup time — this is why
  /// seedB needs to be shown to the user once and kept somewhere safe;
  /// it's the only thing that can open a backup file.
  Future<String?> restoreFromBackup(String path, List<int> seedB) async {
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      final bytes = await file.readAsBytes();
      final parsed = _parseBackupFile(bytes);
      if (parsed == null) return null;
      final crypto = CryptoServiceProvider.instance;
      final key = await crypto.sha256(seedB);
      final plaintext = await crypto.decrypt(
        key: key,
        nonce: parsed.nonce,
        ciphertext: parsed.ciphertext,
      );
      return utf8.decode(plaintext);
    } catch (_) {
      return null;
    }
  }

  List<int> _buildBackupFile({required List<int> nonce, required List<int> ciphertext}) {
    final w = BytesBuilder();
    w.add(utf8.encode('MBAK'));
    w.addByte(nonce.length & 0xFF);
    w.add(nonce);
    final len = ciphertext.length;
    w.addByte((len >> 24) & 0xFF);
    w.addByte((len >> 16) & 0xFF);
    w.addByte((len >> 8) & 0xFF);
    w.addByte(len & 0xFF);
    w.add(ciphertext);
    return w.toBytes();
  }

  ({List<int> nonce, List<int> ciphertext})? _parseBackupFile(List<int> data) {
    if (data.length < 9 || utf8.decode(data.sublist(0, 4)) != 'MBAK') return null;
    var o = 4;
    final nonceLen = data[o]; o += 1;
    if (data.length < o + nonceLen + 4) return null;
    final nonce = data.sublist(o, o + nonceLen); o += nonceLen;
    final len = (data[o] << 24) | (data[o + 1] << 16) | (data[o + 2] << 8) | data[o + 3];
    o += 4;
    if (data.length < o + len) return null;
    final ciphertext = data.sublist(o, o + len);
    return (nonce: nonce, ciphertext: ciphertext);
  }

  Future<List<File>> listBackups() async {
    final dirPath = await getPublicStorageDir();
    final dir = Directory(dirPath);
    if (!await dir.exists()) return [];
    final files = dir.listSync().where((f) =>
        f is File && f.path.contains('backup_vault_') && f.path.endsWith('.mbak'));
    return files.cast<File>().toList()
      ..sort((a, b) => b.path.compareTo(a.path));
  }

  void dispose() {
    _stopTimer();
  }
}