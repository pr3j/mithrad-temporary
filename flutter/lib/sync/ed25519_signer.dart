import 'package:cryptography/cryptography.dart';

/// Thin, isolated wrapper around package:cryptography's Ed25519 — kept in
/// one file on purpose. This is the one piece of new crypto surface this
/// sync feature needs; if anything about the package API needs adjusting
/// once this actually builds, it should only ever need fixing here, not
/// scattered across every file that signs or verifies something.
class Ed25519KeyPair {
  final SimpleKeyPair _keyPair;
  final List<int> publicKeyBytes;

  Ed25519KeyPair._(this._keyPair, this.publicKeyBytes);

  static final _algorithm = Ed25519();

  /// Generates a brand-new random identity keypair.
  static Future<Ed25519KeyPair> generate() async {
    final kp = await _algorithm.newKeyPair();
    final pub = await kp.extractPublicKey();
    return Ed25519KeyPair._(kp, pub.bytes);
  }

  /// Deterministically reconstructs a keypair from a stored 32-byte seed.
  /// This is what actually gets persisted to disk — never sign/verify
  /// keys directly, always the seed, so storage stays a single 32-byte
  /// value (still needs to be written somewhere access-controlled; see
  /// device_identity.dart / admin_identity.dart for where and how).
  static Future<Ed25519KeyPair> fromSeed(List<int> seed) async {
    final kp = await _algorithm.newKeyPairFromSeed(seed);
    final pub = await kp.extractPublicKey();
    return Ed25519KeyPair._(kp, pub.bytes);
  }

  Future<List<int>> extractSeed() async {
    final data = await _keyPair.extractPrivateKeyBytes();
    return data;
  }

  Future<List<int>> sign(List<int> message) async {
    final sig = await _algorithm.sign(message, keyPair: _keyPair);
    return sig.bytes;
  }
}

/// Verifies a signature against a known public key. Doesn't need the
/// private key or the full keypair — this is what every device does when
/// checking an admin approval, using the admin's public key it already
/// has on file from pairing.
Future<bool> ed25519Verify({
  required List<int> message,
  required List<int> signatureBytes,
  required List<int> publicKeyBytes,
}) async {
  try {
    final publicKey = SimplePublicKey(publicKeyBytes, type: KeyPairType.ed25519);
    final signature = Signature(signatureBytes, publicKey: publicKey);
    return await Ed25519().verify(message, signature: signature);
  } catch (_) {
    // Malformed key/signature bytes — never treat as valid.
    return false;
  }
}
