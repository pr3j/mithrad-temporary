import 'dart:convert';
import 'dart:math';
import '../crypto/crypto_service_provider.dart';
import 'device_identity.dart';

/// What the admin device encodes into the QR code. Scanning this — an
/// action the person deliberately performs, pointing one device's camera
/// at another they physically have in hand — IS the trust anchor for the
/// whole pairing: it's how the joining device learns the admin's real
/// public key without trusting the network at all.
class PairingOffer {
  final String adminPublicKeyHex;
  final String pairingTokenHex;
  final DateTime expiresAt;

  const PairingOffer({
    required this.adminPublicKeyHex,
    required this.pairingTokenHex,
    required this.expiresAt,
  });

  /// Admin side: call this to generate what goes into the QR code.
  /// [adminPublicKeyBytes] comes from the already-unlocked admin keypair
  /// (see admin_identity.dart) — generating/unlocking that is a separate,
  /// deliberate step the admin does before showing this QR code.
  static PairingOffer create(List<int> adminPublicKeyBytes, {Duration validFor = const Duration(minutes: 5)}) {
    final token = _randomBytes(32);
    return PairingOffer(
      adminPublicKeyHex: _bytesToHex(adminPublicKeyBytes),
      pairingTokenHex: _bytesToHex(token),
      expiresAt: DateTime.now().add(validFor),
    );
  }

  String toQrPayload() => jsonEncode({
        'v': 1,
        'admin_pk': adminPublicKeyHex,
        'token': pairingTokenHex,
        'expires': expiresAt.toIso8601String(),
      });

  static PairingOffer? fromQrPayload(String payload) {
    try {
      final json = jsonDecode(payload) as Map<String, dynamic>;
      if (json['v'] != 1) return null;
      final offer = PairingOffer(
        adminPublicKeyHex: json['admin_pk'] as String,
        pairingTokenHex: json['token'] as String,
        expiresAt: DateTime.parse(json['expires'] as String),
      );
      if (DateTime.now().isAfter(offer.expiresAt)) return null; // expired — reject, don't warn why over the wire
      return offer;
    } catch (_) {
      return null;
    }
  }

  List<int> get adminPublicKeyBytes => _hexToBytes(adminPublicKeyHex);
  List<int> get pairingTokenBytes => _hexToBytes(pairingTokenHex);

  /// Key used to encrypt the handshake messages that follow the QR scan —
  /// derived from the token, which only the two devices in physical
  /// proximity of each other ever see. sha256 is fine here (not PBKDF2):
  /// this is a 256-bit random token, not a human-guessable password, so
  /// there's no offline-guessing risk to slow down.
  Future<List<int>> deriveHandshakeKey() => CryptoServiceProvider.instance.sha256(pairingTokenBytes);
}

/// Sent by the joining device to the admin device once it's scanned the
/// QR code, encrypted under the token-derived key. Actual LAN transport
/// for this (finding the admin device and sending these bytes) is the
/// next piece to build — this defines the message, not the wire.
class PairingResponse {
  final String deviceId;
  final String devicePublicKeyHex;
  final String displayName;

  const PairingResponse({required this.deviceId, required this.devicePublicKeyHex, required this.displayName});

  static Future<PairingResponse> fromThisDevice(String displayName) async {
    final identity = await DeviceIdentity.load();
    return PairingResponse(
      deviceId: identity.deviceId,
      devicePublicKeyHex: identity.deviceId, // deviceId IS the pubkey hex — see DeviceIdentity
      displayName: displayName,
    );
  }

  Map<String, dynamic> toJson() => {
        'device_id': deviceId,
        'device_pk': devicePublicKeyHex,
        'name': displayName,
      };

  static PairingResponse fromJson(Map<String, dynamic> json) => PairingResponse(
        deviceId: json['device_id'] as String,
        devicePublicKeyHex: json['device_pk'] as String,
        displayName: json['name'] as String? ?? 'Unnamed device',
      );

  /// Encrypts this response under the pairing offer's handshake key —
  /// what actually goes out over the LAN connection once it exists.
  Future<Map<String, List<int>>> encryptFor(PairingOffer offer) async {
    final crypto = CryptoServiceProvider.instance;
    final key = await offer.deriveHandshakeKey();
    return crypto.encrypt(key: key, plaintext: utf8.encode(jsonEncode(toJson())));
  }

  static Future<PairingResponse?> decryptFrom(
    PairingOffer offer, {
    required List<int> nonce,
    required List<int> ciphertext,
  }) async {
    try {
      final crypto = CryptoServiceProvider.instance;
      final key = await offer.deriveHandshakeKey();
      final plaintext = await crypto.decrypt(key: key, nonce: nonce, ciphertext: ciphertext);
      return PairingResponse.fromJson(jsonDecode(utf8.decode(plaintext)) as Map<String, dynamic>);
    } catch (_) {
      return null; // wrong/expired token, tampered bytes — reject silently, don't leak which
    }
  }
}

List<int> _randomBytes(int n) {
  final rnd = Random.secure();
  return List<int>.generate(n, (_) => rnd.nextInt(256));
}

String _bytesToHex(List<int> bytes) => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> _hexToBytes(String hex) {
  final clean = hex.length.isOdd ? '0$hex' : hex;
  return [for (var i = 0; i < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16)];
}
