import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'ed25519_signer.dart';

/// This device's own identity keypair — used to authenticate which device
/// sent a queue item, not to protect vault secrecy. Persisted as a
/// 32-byte seed in the app's private sandbox.
///
/// TODO(hardening): like the biometric-unlock gap flagged earlier, this
/// would be stronger wrapped in Android Keystore-backed secure storage
/// instead of a plain file in the app sandbox. Flagging rather than
/// quietly shipping it as if it were already hardware-backed.
class DeviceIdentity {
  static DeviceIdentity? _cached;

  final Ed25519KeyPair keyPair;
  final String deviceId; // hex of the public key — stable, collision-free

  DeviceIdentity._(this.keyPair, this.deviceId);

  static Future<DeviceIdentity> load() async {
    if (_cached != null) return _cached!;
    final file = await _identityFile();
    if (await file.exists()) {
      final seedHex = (await file.readAsString()).trim();
      final seed = _hexToBytes(seedHex);
      final kp = await Ed25519KeyPair.fromSeed(seed);
      _cached = DeviceIdentity._(kp, _bytesToHex(kp.publicKeyBytes));
      return _cached!;
    }
    final kp = await Ed25519KeyPair.generate();
    final seed = await kp.extractSeed();
    await file.writeAsString(_bytesToHex(seed));
    _cached = DeviceIdentity._(kp, _bytesToHex(kp.publicKeyBytes));
    return _cached!;
  }

  Future<List<int>> sign(List<int> message) => keyPair.sign(message);

  static Future<File> _identityFile() async {
    final dir = await getApplicationDocumentsDirectory();
    final syncDir = Directory('${dir.path}/sync');
    if (!await syncDir.exists()) await syncDir.create(recursive: true);
    return File('${syncDir.path}/device_identity.seed');
  }

  static List<int> _hexToBytes(String hex) {
    final clean = hex.length.isOdd ? '0$hex' : hex;
    return [for (var i = 0; i < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16)];
  }

  static String _bytesToHex(List<int> bytes) => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// A peer device this device has paired with, as recorded locally after a
/// successful QR pairing handshake.
class TrustedDevice {
  final String deviceId;
  final List<int> publicKeyBytes;
  final String displayName;
  final DateTime pairedAt;
  final bool isAdmin;

  const TrustedDevice({
    required this.deviceId,
    required this.publicKeyBytes,
    required this.displayName,
    required this.pairedAt,
    required this.isAdmin,
  });

  Map<String, dynamic> toJson() => {
        'device_id': deviceId,
        'public_key_hex': DeviceIdentity._bytesToHex(publicKeyBytes),
        'display_name': displayName,
        'paired_at': pairedAt.toIso8601String(),
        'is_admin': isAdmin,
      };

  factory TrustedDevice.fromJson(Map<String, dynamic> json) => TrustedDevice(
        deviceId: json['device_id'] as String,
        publicKeyBytes: DeviceIdentity._hexToBytes(json['public_key_hex'] as String),
        displayName: json['display_name'] as String? ?? 'Unnamed device',
        pairedAt: DateTime.parse(json['paired_at'] as String),
        isAdmin: json['is_admin'] as bool? ?? false,
      );
}

/// Local store of every device this device has paired with, plus which
/// one(s) hold admin signing authority. Public keys aren't secret, so this
/// is plain JSON — its integrity matters, not its confidentiality.
class TrustedDeviceStore {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    final syncDir = Directory('${dir.path}/sync');
    if (!await syncDir.exists()) await syncDir.create(recursive: true);
    return File('${syncDir.path}/trusted_devices.json');
  }

  static Future<List<TrustedDevice>> loadAll() async {
    final file = await _file();
    if (!await file.exists()) return [];
    try {
      final list = jsonDecode(await file.readAsString()) as List<dynamic>;
      return list.map((e) => TrustedDevice.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> addOrUpdate(TrustedDevice device) async {
    final all = await loadAll();
    all.removeWhere((d) => d.deviceId == device.deviceId);
    all.add(device);
    await _saveAll(all);
  }

  static Future<void> remove(String deviceId) async {
    final all = await loadAll();
    all.removeWhere((d) => d.deviceId == deviceId);
    await _saveAll(all);
  }

  static Future<void> _saveAll(List<TrustedDevice> devices) async {
    final file = await _file();
    await file.writeAsString(jsonEncode(devices.map((d) => d.toJson()).toList()));
  }

  static Future<TrustedDevice?> currentAdmin() async {
    final all = await loadAll();
    for (final d in all) {
      if (d.isAdmin) return d;
    }
    return null;
  }
}
