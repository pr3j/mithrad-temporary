import 'dart:convert';
import 'dart:typed_data';
import '../crypto/crypto_service_provider.dart';
import 'emergency_blob.dart';

/// On-disk encrypted vault file format (Flutter, v3).
///
/// This class only handles framing/serialization of the encrypted
/// container — it never sees vault plaintext. The caller (VaultProvider)
/// derives keys and calls CryptoService.encrypt/decrypt; this class packs
/// and unpacks the resulting bytes.
///
/// Two things live in the clear header, outside the encrypted body, and
/// for the same underlying reason: both have to be usable before the
/// master password is known.
///
/// - Duress block: the suffix has to be checkable from *any* typed
///   input — including a wrong prefix — before a real unlock is even
///   attempted. What's exposed is a salted hash of the suffix and its
///   length, never the suffix itself. An attacker with the file can
///   learn "a duress feature might be configured, N characters long" —
///   not the suffix or the master password.
/// - Emergency (Shamir) block: recovery exists specifically for when the
///   master password is lost, so it can't be locked behind that same
///   password. What's exposed is the master key encrypted under a
///   separate random recovery key (itself never stored, only its
///   Shamir-split shares — held by the user, not this file) plus a
///   salted hash of that recovery key for verification. See
///   emergency_blob.dart for the full design.
///
/// Both make the same tradeoff every scheme like this does: deniability/
/// recoverability holds against someone without the shares/suffix, not
/// against forensic analysis of the file format revealing a feature is
/// configured at all.
///
/// Layout:
///   [0..4)                     magic:           u32 BE = 0x4D544846 ("MTHF")
///   [4..8)                     version:         u32 BE = 3
///   [8..9)                     saltLen:         u8
///   [9..9+S)                   masterSalt:      raw (S = saltLen)
///   [9+S..10+S)                 duressFlag:      u8 (0/1)
///   -- if duressFlag == 1 --
///   [..+1)                      suffixLen:       u8   (# trailing chars to test)
///   [..+1)                      duressSaltLen:   u8
///   [..+D)                      duressSalt:      raw (D = duressSaltLen)
///   [..+32)                     duressHash:      sha256(duressSalt ++ suffix), 32 bytes
///   -- end optional block --
///   [..+1)                     emergencyFlag:   u8 (0/1)
///   -- if emergencyFlag == 1 --
///   [..+4)                      emergencyLen:    u32 BE
///   [..+E)                      emergencyJson:   UTF-8 JSON (EmergencyBlob.toJson())
///   -- end optional block --
///   [..+1)                     nonceLen:        u8
///   [..+N)                     nonce:           raw (N = nonceLen)
///   [..+4)                     bodyLen:         u32 BE
///   [..+B)                     body:            AES-256-GCM ciphertext || 16-byte tag
///
/// NOTE: not currently byte-compatible with the desktop app's MTHR3 format
/// (different KDF, different framing, no duress concept on desktop yet).
/// Flagging that as a deliberate later decision, not an oversight.
class VaultFormat {
  VaultFormat._();

  static const _magic = 0x4D544846;
  static const _version = 3;

  static List<int> build({
    required List<int> masterSalt,
    DuressConfig? duress,
    EmergencyBlob? emergency,
    required List<int> nonce,
    required List<int> ciphertext,
  }) {
    _checkLen('masterSalt', masterSalt.length);
    _checkLen('nonce', nonce.length);
    if (duress != null) {
      _checkLen('duress suffix', duress.suffixLen);
      _checkLen('duress salt', duress.salt.length);
      if (duress.hash.length != 32) {
        throw ArgumentError('duress hash must be 32 bytes (sha256)');
      }
    }

    final w = BytesBuilder();
    _u32(w, _magic);
    _u32(w, _version);
    _u8(w, masterSalt.length);
    w.add(masterSalt);

    if (duress == null) {
      _u8(w, 0);
    } else {
      _u8(w, 1);
      _u8(w, duress.suffixLen);
      _u8(w, duress.salt.length);
      w.add(duress.salt);
      w.add(duress.hash);
    }

    if (emergency == null) {
      _u8(w, 0);
    } else {
      _u8(w, 1);
      final json = utf8.encode(jsonEncode(emergency.toJson()));
      _u32(w, json.length);
      w.add(json);
    }

    _u8(w, nonce.length);
    w.add(nonce);
    _u32(w, ciphertext.length);
    w.add(ciphertext);
    return w.toBytes();
  }

  /// Reads just enough of the file to check whether [candidateSuffix] (the
  /// last N characters of whatever was typed) matches the configured
  /// duress suffix — without touching the encrypted body at all. Safe to
  /// call before any password is known to be right or wrong.
  static Future<bool> matchesDuressSuffix(List<int> fileBytes, String typedInput) async {
    final header = _readHeader(fileBytes);
    if (header == null || header.duress == null) return false;
    final d = header.duress!;
    if (typedInput.length < d.suffixLen) return false;
    final candidate = typedInput.substring(typedInput.length - d.suffixLen);
    final computed = await _sha256(<int>[...d.salt, ...candidate.codeUnits]);
    return _constantTimeEquals(computed, d.hash);
  }

  static VaultFileParseResult parse(List<int> data) {
    final header = _readHeader(data);
    if (header == null) return VaultFileParseResult.error('File too small or corrupt');
    return VaultFileParseResult.ok(
      masterSalt: header.masterSalt,
      duress: header.duress == null
          ? null
          : DuressConfig(
              suffixLen: header.duress!.suffixLen,
              salt: header.duress!.salt,
              hash: header.duress!.hash,
            ),
      emergency: header.emergency,
      nonce: header.nonce,
      ciphertext: header.ciphertext,
    );
  }

  static _Header? _readHeader(List<int> data) {
    if (data.length < 10) return null;
    final bytes = Uint8List.fromList(data);
    final r = ByteData.view(bytes.buffer);
    var o = 0;

    if (r.getUint32(o, Endian.big) != _magic) return null;
    o += 4;
    final version = r.getUint32(o, Endian.big);
    o += 4;
    if (version != _version) return null;

    if (data.length < o + 1) return null;
    final saltLen = r.getUint8(o); o += 1;
    if (data.length < o + saltLen) return null;
    final masterSalt = bytes.sublist(o, o + saltLen); o += saltLen;

    if (data.length < o + 1) return null;
    final duressFlag = r.getUint8(o); o += 1;
    _DuressHeader? duress;
    if (duressFlag == 1) {
      if (data.length < o + 2) return null;
      final suffixLen = r.getUint8(o); o += 1;
      final dSaltLen = r.getUint8(o); o += 1;
      if (data.length < o + dSaltLen + 32) return null;
      final dSalt = bytes.sublist(o, o + dSaltLen); o += dSaltLen;
      final dHash = bytes.sublist(o, o + 32); o += 32;
      duress = _DuressHeader(suffixLen: suffixLen, salt: dSalt, hash: dHash);
    }

    if (data.length < o + 1) return null;
    final emergencyFlag = r.getUint8(o); o += 1;
    EmergencyBlob? emergency;
    if (emergencyFlag == 1) {
      if (data.length < o + 4) return null;
      final len = r.getUint32(o, Endian.big); o += 4;
      if (data.length < o + len) return null;
      try {
        final json = jsonDecode(utf8.decode(bytes.sublist(o, o + len))) as Map<String, dynamic>;
        emergency = EmergencyBlob.fromJson(json);
      } catch (_) {
        return null;
      }
      o += len;
    }

    if (data.length < o + 1) return null;
    final nonceLen = r.getUint8(o); o += 1;
    if (data.length < o + nonceLen) return null;
    final nonce = bytes.sublist(o, o + nonceLen); o += nonceLen;

    if (data.length < o + 4) return null;
    final bodyLen = r.getUint32(o, Endian.big); o += 4;
    if (data.length < o + bodyLen) return null;
    final body = bytes.sublist(o, o + bodyLen);

    return _Header(masterSalt: masterSalt, duress: duress, emergency: emergency, nonce: nonce, ciphertext: body);
  }

  static Future<List<int>> _sha256(List<int> input) => CryptoServiceProvider.instance.sha256(input);

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static void _checkLen(String name, int len) {
    if (len < 0 || len > 255) throw ArgumentError('$name length must fit in a byte (0-255), got $len');
  }

  static void _u8(BytesBuilder b, int v) => b.addByte(v & 0xFF);
  static void _u32(BytesBuilder b, int v) {
    b.addByte((v >> 24) & 0xFF);
    b.addByte((v >> 16) & 0xFF);
    b.addByte((v >> 8) & 0xFF);
    b.addByte(v & 0xFF);
  }
}

class DuressConfig {
  final int suffixLen;
  final List<int> salt;
  final List<int> hash;
  const DuressConfig({required this.suffixLen, required this.salt, required this.hash});
}

class _DuressHeader {
  final int suffixLen;
  final List<int> salt;
  final List<int> hash;
  const _DuressHeader({required this.suffixLen, required this.salt, required this.hash});
}

class _Header {
  final List<int> masterSalt;
  final _DuressHeader? duress;
  final EmergencyBlob? emergency;
  final List<int> nonce;
  final List<int> ciphertext;
  const _Header({required this.masterSalt, required this.duress, required this.emergency, required this.nonce, required this.ciphertext});
}

class VaultFileParseResult {
  final bool success;
  final List<int> masterSalt;
  final DuressConfig? duress;
  final EmergencyBlob? emergency;
  final List<int> nonce;
  final List<int> ciphertext;
  final String? error;

  const VaultFileParseResult._({
    this.success = true,
    this.masterSalt = const [],
    this.duress,
    this.emergency,
    this.nonce = const [],
    this.ciphertext = const [],
    this.error,
  });

  factory VaultFileParseResult.ok({
    required List<int> masterSalt,
    DuressConfig? duress,
    EmergencyBlob? emergency,
    required List<int> nonce,
    required List<int> ciphertext,
  }) => VaultFileParseResult._(masterSalt: masterSalt, duress: duress, emergency: emergency, nonce: nonce, ciphertext: ciphertext);

  factory VaultFileParseResult.error(String msg) => VaultFileParseResult._(success: false, error: msg);
}
