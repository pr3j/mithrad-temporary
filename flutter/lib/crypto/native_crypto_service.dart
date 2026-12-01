import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart' as crypto;
import 'crypto_service.dart';

final class NativeCryptoService implements CryptoService {
  @override
  Future<List<int>> deriveKey({
    required String password,
    required List<int> salt,
    int outputLength = 32,
  }) async {
    return _pbkdf2(password: password, salt: salt, iterations: 600000, keyLength: outputLength);
  }

  @override
  Future<Map<String, List<int>>> encrypt({
    required List<int> key,
    required List<int> plaintext,
    List<int>? aad,
  }) async {
    final nonce = generateNonce();
    final ciphertext = _aes256GcmEncrypt(key: key, nonce: nonce, plaintext: plaintext, aad: aad);
    return {'nonce': nonce, 'ciphertext': ciphertext};
  }

  @override
  Future<List<int>> decrypt({
    required List<int> key,
    required List<int> nonce,
    required List<int> ciphertext,
    List<int>? aad,
  }) async {
    return _aes256GcmDecrypt(key: key, nonce: nonce, ciphertext: ciphertext, aad: aad);
  }

  @override
  Future<List<int>> sha256(List<int> data) async {
    return crypto.sha256.convert(data).bytes.toList();
  }

  @override
  Future<List<int>> hmacSha256({required List<int> key, required List<int> data}) async {
    final hmac = crypto.Hmac(crypto.sha256, key);
    return hmac.convert(data).bytes.toList();
  }

  @override
  List<int> generateSalt({int length = 32}) => _randomBytes(length);

  @override
  List<int> generateNonce() => _randomBytes(12);

  @override
  String generateUuid() {
    final bytes = _randomBytes(16);
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    return '${_hex(bytes, 0, 4)}-${_hex(bytes, 4, 2)}-${_hex(bytes, 6, 2)}-${_hex(bytes, 8, 2)}-${_hex(bytes, 10, 6)}';
  }

  @override
  String generatePassword({
    int length = 24, bool uppercase = true, bool lowercase = true,
    bool digits = true, bool symbols = true, bool excludeAmbiguous = false,
  }) {
    final chars = StringBuffer();
    if (uppercase) chars.write('ABCDEFGHIJKLMNOPQRSTUVWXYZ');
    if (lowercase) chars.write('abcdefghijklmnopqrstuvwxyz');
    if (digits) chars.write('0123456789');
    if (symbols) chars.write(r'!@#\$%^&*()-_=+[]{}|;:,.<>?/~');
    var pool = chars.toString();
    if (excludeAmbiguous) pool = pool.replaceAll(RegExp(r'[l1Io0O]'), '');
    final result = StringBuffer();
    final bytes = _randomBytes(length);
    for (var i = 0; i < length; i++) {
      result.write(pool[bytes[i] % pool.length]);
    }
    return result.toString();
  }

  @override
  List<String> generateDiceware({int wordCount = 6}) {
    return List.generate(wordCount, (_) {
      final bytes = _randomBytes(4);
      final num = (bytes[0] << 24 | bytes[1] << 16 | bytes[2] << 8 | bytes[3]) % 7776;
      return _dicewareWords[num.abs()];
    });
  }

  @override
  String generatePin({int length = 6}) {
    final bytes = _randomBytes(length);
    return List.generate(length, (i) => (bytes[i] % 10).toString()).join();
  }

  @override
  String generatePronounceable({int length = 16}) {
    const vowels = 'aeiou';
    const consonants = 'bcdfghjklmnpqrstvwxyz';
    final result = StringBuffer();
    final bytes = _randomBytes(length);
    for (var i = 0; i < length; i++) {
      result.write(i.isEven
          ? consonants[bytes[i] % consonants.length]
          : vowels[bytes[i] % vowels.length]);
    }
    return result.toString();
  }

  @override
  String generateAppleStyle({int groups = 4}) {
    const vowels = 'aeiou';
    const consonants = 'bcdfghjklmnpqrstvwxyz';
    final bytes = _randomBytes(groups * 4);
    final parts = <String>[];
    for (var g = 0; g < groups; g++) {
      final cv = StringBuffer();
      cv.write(consonants[bytes[g * 4] % consonants.length]);
      cv.write(vowels[bytes[g * 4 + 1] % vowels.length]);
      cv.write(consonants[bytes[g * 4 + 2] % consonants.length]);
      final digit = bytes[g * 4 + 3] % 10;
      parts.add('$cv$digit');
    }
    return parts.join('-');
  }

  @override
  Future<String> totpCode({
    required List<int> secret,
    int digits = 6,
    int period = 30,
    String algorithm = 'SHA1',
  }) async {
    final key = _base32Decode(String.fromCharCodes(secret));
    final counter = (DateTime.now().millisecondsSinceEpoch ~/ 1000) ~/ period;
    final counterBytes = Uint8List(8);
    for (var i = 7; i >= 0; i--) {
      counterBytes[i] = counter >> ((7 - i) * 8) & 0xff;
    }
    final hash = algorithm == 'SHA256'
        ? await hmacSha256(key: key, data: counterBytes.toList())
        : algorithm == 'SHA512'
            ? _hmacSha512(key, counterBytes.toList())
            : _hmacSha1(key, counterBytes.toList());

    final offset = hash.last & 0x0f;
    final code = ((hash[offset] & 0x7f) << 24) |
        ((hash[offset + 1] & 0xff) << 16) |
        ((hash[offset + 2] & 0xff) << 8) |
        (hash[offset + 3] & 0xff);
    final mod = code % (digits == 8 ? 100000000 : 1000000);
    return mod.toString().padLeft(digits, '0');
  }

  List<int> _base32Decode(String input) {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    final clean = input.replaceAll('=', '').toUpperCase();
    final bytes = <int>[];
    int buffer = 0;
    int bitsRemaining = 0;
    for (int i = 0; i < clean.length; i++) {
      final c = clean[i];
      final val = alphabet.indexOf(c);
      if (val < 0) continue;
      buffer = (buffer << 5) | val;
      bitsRemaining += 5;
      if (bitsRemaining >= 8) {
        bitsRemaining -= 8;
        bytes.add((buffer >> bitsRemaining) & 0xFF);
      }
    }
    return bytes;
  }

  @override
  Future<bool> verifyVaultHash({
    required List<int> vaultBytes,
    required List<int> expectedHash,
  }) async {
    final computed = await hashForVault(vaultBytes);
    if (computed.length != expectedHash.length) return false;
    int diff = 0;
    for (var i = 0; i < computed.length; i++) {
      diff |= computed[i] ^ expectedHash[i];
    }
    return diff == 0;
  }

  @override
  Future<List<int>> hashForVault(List<int> vaultBytes) async {
    return sha256(vaultBytes);
  }

  @override
  Future<String> fingerprintPhrase({required List<int> keyMaterial}) async {
    final domainSep = Uint8List.fromList('Mithrad-fingerprint-phrase-v1'.codeUnits.toList());
    final combined = Uint8List(keyMaterial.length + domainSep.length);
    combined.setRange(0, keyMaterial.length, keyMaterial);
    combined.setRange(keyMaterial.length, combined.length, domainSep);
    final digest = await sha256(combined.toList());

    final words = <String>[];
    const wordCount = 7776;
    for (var i = 0; i < 5; i++) {
      final chunk = digest.sublist(i * 4, i * 4 + 4);
      final n = ((chunk[0] & 0x7f) << 24) | (chunk[1] << 16) | (chunk[2] << 8) | chunk[3];
      final idx = n % wordCount;
      words.add(_dicewareWords[idx]);
    }
    return words.join('-');
  }

  // ── PBKDF2-HMAC-SHA256 ──────────────────────────────────────────────────────

  List<int> _pbkdf2({
    required String password,
    required List<int> salt,
    required int iterations,
    required int keyLength,
  }) {
    final passwordBytes = Uint8List.fromList(password.codeUnits);
    final hLen = 32;
    final blocks = (keyLength + hLen - 1) ~/ hLen;
    final result = Uint8List(keyLength);
    for (var block = 1; block <= blocks; block++) {
      final blockBytes = Uint8List(salt.length + 4);
      blockBytes.setRange(0, salt.length, salt);
      blockBytes[salt.length] = (block >> 24) & 0xff;
      blockBytes[salt.length + 1] = (block >> 16) & 0xff;
      blockBytes[salt.length + 2] = (block >> 8) & 0xff;
      blockBytes[salt.length + 3] = block & 0xff;

      var u = _hmac(passwordBytes, blockBytes.toList());
      var t = Uint8List.fromList(u);
      for (var i = 1; i < iterations; i++) {
        u = _hmac(passwordBytes, u);
        for (var j = 0; j < hLen; j++) {
          t[j] ^= u[j];
        }
      }
      final start = (block - 1) * hLen;
      final end = start + hLen > keyLength ? keyLength : start + hLen;
      result.setRange(start, end, t.sublist(0, end - start));
    }
    return result.toList();
  }

  List<int> _hmac(List<int> key, List<int> data) {
    final hmac = crypto.Hmac(crypto.sha256, key);
    return hmac.convert(data).bytes.toList();
  }

  List<int> _hmacSha1(List<int> key, List<int> data) {
    return crypto.Hmac(crypto.sha1, key).convert(data).bytes.toList();
  }

  List<int> _hmacSha512(List<int> key, List<int> data) {
    return crypto.Hmac(crypto.sha512, key).convert(data).bytes.toList();
  }

  // ── AES-256-GCM ──────────────────────────────────────────────────────────────

  static final _sboxCopy = List<int>.from(_sbox);
  static final _rcon = [0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36];

  List<int> _aes256KeyExpansion(List<int> key) {
    final w = List.filled(60, 0);
    for (var i = 0; i < 8; i++) {
      w[i] = (key[4 * i] << 24) | (key[4 * i + 1] << 16) | (key[4 * i + 2] << 8) | key[4 * i + 3];
    }
    for (var i = 8; i < 60; i++) {
      var temp = w[i - 1];
      if (i % 8 == 0) {
        temp = ((temp << 8) | (temp >> 24)) & 0xffffffff;
        temp = (_sboxCopy[(temp >> 24) & 0xff] << 24) |
            (_sboxCopy[(temp >> 16) & 0xff] << 16) |
            (_sboxCopy[(temp >> 8) & 0xff] << 8) |
            _sboxCopy[temp & 0xff];
        temp ^= (_rcon[(i ~/ 8) - 1] << 24);
      } else if (i % 8 == 4) {
        temp = (_sboxCopy[(temp >> 24) & 0xff] << 24) |
            (_sboxCopy[(temp >> 16) & 0xff] << 16) |
            (_sboxCopy[(temp >> 8) & 0xff] << 8) |
            _sboxCopy[temp & 0xff];
      }
      w[i] = w[i - 8] ^ temp;
    }
    return w;
  }

  void _addRoundKey(Uint8List state, List<int> w, int round) {
    for (var i = 0; i < 4; i++) {
      final k = w[round * 4 + i];
      for (var j = 0; j < 4; j++) {
        state[i * 4 + j] ^= (k >> (24 - j * 8)) & 0xff;
      }
    }
  }

  void _subBytes(Uint8List state) {
    for (var i = 0; i < 16; i++) {
      state[i] = _sboxCopy[state[i]];
    }
  }

  void _shiftRows(Uint8List state) {
    for (var r = 1; r < 4; r++) {
      for (var s = 0; s < r; s++) {
        final t = state[r];
        for (var c = 0; c < 3; c++) {
          state[r + c * 4] = state[r + (c + 1) * 4];
        }
        state[r + 12] = t;
      }
    }
  }

  int _gmul(int a, int b) {
    int p = 0;
    for (var i = 0; i < 8; i++) {
      if ((b & 1) != 0) p ^= a;
      final hi = a & 0x80;
      a = (a << 1) & 0xff;
      if (hi != 0) a ^= 0x1b;
      b >>= 1;
    }
    return p;
  }

  void _mixColumns(Uint8List state) {
    for (var c = 0; c < 4; c++) {
      final i = c * 4;
      final a = [state[i], state[i + 1], state[i + 2], state[i + 3]];
      state[i] = _gmul(a[0], 2) ^ _gmul(a[1], 3) ^ a[2] ^ a[3];
      state[i + 1] = a[0] ^ _gmul(a[1], 2) ^ _gmul(a[2], 3) ^ a[3];
      state[i + 2] = a[0] ^ a[1] ^ _gmul(a[2], 2) ^ _gmul(a[3], 3);
      state[i + 3] = _gmul(a[0], 3) ^ a[1] ^ a[2] ^ _gmul(a[3], 2);
    }
  }

  Uint8List _aes256EncryptBlock(List<int> key, Uint8List block) {
    final w = _aes256KeyExpansion(key);
    final state = Uint8List.fromList(block);
    _addRoundKey(state, w, 0);
    for (var round = 1; round < 14; round++) {
      _subBytes(state);
      _shiftRows(state);
      _mixColumns(state);
      _addRoundKey(state, w, round);
    }
    _subBytes(state);
    _shiftRows(state);
    _addRoundKey(state, w, 14);
    return state;
  }

  Uint8List _ghash(Uint8List h, Uint8List data) {
    final y = Uint8List(16);
    for (var i = 0; i < data.length; i += 16) {
      for (var j = 0; j < 16; j++) {
        y[j] ^= (i + j < data.length ? data[i + j] : 0);
      }
      _gcmMul(y, h);
    }
    return y;
  }

  void _gcmMul(Uint8List x, Uint8List y) {
    final z = Uint8List(16);
    final v = Uint8List.fromList(y);
    for (var i = 0; i < 128; i++) {
      if ((x[i ~/ 8] >> (7 - i % 8) & 1) != 0) {
        for (var j = 0; j < 16; j++) {
          z[j] ^= v[j];
        }
      }
      final lsb = v[15] & 1;
      for (var j = 15; j > 0; j--) {
        v[j] = ((v[j] >> 1) | (v[j - 1] << 7)) & 0xff;
      }
      v[0] >>= 1;
      if (lsb != 0) v[0] ^= 0xe1;
    }
    x.setRange(0, 16, z);
  }

  List<int> _aes256GcmEncrypt({
    required List<int> key,
    required List<int> nonce,
    required List<int> plaintext,
    List<int>? aad,
  }) {
    final aadBytes = Uint8List.fromList(aad ?? []);
    final ptBytes = Uint8List.fromList(plaintext);
    final hBlock = Uint8List(16);
    final h = _aes256EncryptBlock(key, hBlock);

    final j0 = Uint8List(16);
    j0.setRange(0, 12, nonce);
    j0[15] = 1;

    final ct = Uint8List(ptBytes.length);
    var ctr = Uint8List.fromList(j0);
    for (var i = 0; i < ptBytes.length; i += 16) {
      for (var j = 15; j >= 12; j--) {
        if (++ctr[j] != 0) break;
      }
      final e = _aes256EncryptBlock(key, ctr);
      for (var j = 0; j < 16 && i + j < ptBytes.length; j++) {
        ct[i + j] = ptBytes[i + j] ^ e[j];
      }
    }

    final authData = Uint8List(aadBytes.length + ptBytes.length + 16);
    authData.setRange(0, aadBytes.length, aadBytes);
    authData.setRange(aadBytes.length, aadBytes.length + ptBytes.length, ct);
    final lenBlock = Uint8List(16);
    lenBlock[0] = (aadBytes.length * 8) >> 56;
    lenBlock[1] = (aadBytes.length * 8) >> 48;
    lenBlock[2] = (aadBytes.length * 8) >> 40;
    lenBlock[3] = (aadBytes.length * 8) >> 32;
    lenBlock[4] = (aadBytes.length * 8) >> 24;
    lenBlock[5] = (aadBytes.length * 8) >> 16;
    lenBlock[6] = (aadBytes.length * 8) >> 8;
    lenBlock[7] = aadBytes.length * 8;
    lenBlock[8] = (ptBytes.length * 8) >> 56;
    lenBlock[9] = (ptBytes.length * 8) >> 48;
    lenBlock[10] = (ptBytes.length * 8) >> 40;
    lenBlock[11] = (ptBytes.length * 8) >> 32;
    lenBlock[12] = (ptBytes.length * 8) >> 24;
    lenBlock[13] = (ptBytes.length * 8) >> 16;
    lenBlock[14] = (ptBytes.length * 8) >> 8;
    lenBlock[15] = ptBytes.length * 8;

    final fullAuth = Uint8List(authData.length + 16);
    fullAuth.setRange(0, authData.length, authData);
    fullAuth.setRange(authData.length, authData.length + 16, lenBlock);

    final s = _ghash(h, fullAuth);
    final e0 = _aes256EncryptBlock(key, j0);
    final tag = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      tag[i] = s[i] ^ e0[i];
    }

    final result = Uint8List(ct.length + 16);
    result.setRange(0, ct.length, ct);
    result.setRange(ct.length, ct.length + 16, tag);
    return result.toList();
  }

  List<int> _aes256GcmDecrypt({
    required List<int> key,
    required List<int> nonce,
    required List<int> ciphertext,
    List<int>? aad,
  }) {
    if (ciphertext.length < 16) throw ArgumentError('Ciphertext too short');
    final aadBytes = Uint8List.fromList(aad ?? []);
    final ct = Uint8List.fromList(ciphertext.sublist(0, ciphertext.length - 16));
    final tag = Uint8List.fromList(ciphertext.sublist(ciphertext.length - 16));
    final hBlock = Uint8List(16);
    final h = _aes256EncryptBlock(key, hBlock);

    final j0 = Uint8List(16);
    j0.setRange(0, 12, nonce);
    j0[15] = 1;

    final pt = Uint8List(ct.length);
    var ctr = Uint8List.fromList(j0);
    for (var i = 0; i < ct.length; i += 16) {
      for (var j = 15; j >= 12; j--) {
        if (++ctr[j] != 0) break;
      }
      final e = _aes256EncryptBlock(key, ctr);
      for (var j = 0; j < 16 && i + j < ct.length; j++) {
        pt[i + j] = ct[i + j] ^ e[j];
      }
    }

    final authData = Uint8List(aadBytes.length + ct.length + 16);
    authData.setRange(0, aadBytes.length, aadBytes);
    authData.setRange(aadBytes.length, aadBytes.length + ct.length, ct);
    final lenBlock = Uint8List(16);
    lenBlock[0] = (aadBytes.length * 8) >> 56;
    lenBlock[1] = (aadBytes.length * 8) >> 48;
    lenBlock[2] = (aadBytes.length * 8) >> 40;
    lenBlock[3] = (aadBytes.length * 8) >> 32;
    lenBlock[4] = (aadBytes.length * 8) >> 24;
    lenBlock[5] = (aadBytes.length * 8) >> 16;
    lenBlock[6] = (aadBytes.length * 8) >> 8;
    lenBlock[7] = aadBytes.length * 8;
    lenBlock[8] = (ct.length * 8) >> 56;
    lenBlock[9] = (ct.length * 8) >> 48;
    lenBlock[10] = (ct.length * 8) >> 40;
    lenBlock[11] = (ct.length * 8) >> 32;
    lenBlock[12] = (ct.length * 8) >> 24;
    lenBlock[13] = (ct.length * 8) >> 16;
    lenBlock[14] = (ct.length * 8) >> 8;
    lenBlock[15] = ct.length * 8;

    final fullAuth = Uint8List(authData.length + 16);
    fullAuth.setRange(0, authData.length, authData);
    fullAuth.setRange(authData.length, authData.length + 16, lenBlock);

    final s = _ghash(h, fullAuth);
    final e0 = _aes256EncryptBlock(key, j0);
    final computedTag = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      computedTag[i] = s[i] ^ e0[i];
    }

    int diff = 0;
    for (var i = 0; i < 16; i++) {
      diff |= tag[i] ^ computedTag[i];
    }
    if (diff != 0) throw ArgumentError('Authentication failed');

    return pt.toList();
  }

  List<int> _randomBytes(int length) {
    final rng = Random.secure();
    return List.generate(length, (_) => rng.nextInt(256));
  }

  String _hex(List<int> bytes, int start, int count) {
    return bytes.skip(start).take(count).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static const _sbox = [
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
  ];

  static const _dicewareWords = <String>[
    'abacus', 'abbey', 'abdomen', 'abduct', 'abhors', 'abided', 'ablaze',
    'aboard', 'abodes', 'aborts', 'abound', 'abrade', 'abrupt', 'absent',
    'absorb', 'absurd', 'abused', 'accede', 'accent', 'accept', 'access',
    'accord', 'accrue', 'accuse', 'acetic', 'aching', 'acidic', 'acorns',
    'across', 'acting', 'action', 'active', 'actors', 'actual', 'acuity',
    'acumen', 'adages', 'adapts', 'addend', 'adders', 'addict', 'address',
    'adept', 'adhere', 'adjust', 'admire', 'admit', 'adobes', 'adopt',
    'adored', 'adorns', 'adrift', 'adroit', 'adsorb', 'adults', 'advent',
    'adverb', 'advert', 'advise', 'aerial', 'aerosol', 'affair', 'affect',
    'affirm', 'afford', 'afloat', 'afraid', 'africa', 'agenda', 'agents',
    'agile', 'agitate', 'agreed', 'agrees', 'aiding', 'aiming', 'aired',
    'alarms', 'alaska', 'albeit', 'albino', 'albums', 'alchemy', 'alcove',
    'alerts', 'alfalfa', 'algebra', 'aliens', 'alight', 'aligns', 'alkali',
    'allays', 'allege', 'allele', 'allied', 'allies', 'allots', 'allows',
    'alloys', 'allure', 'almonds', 'almost', 'alpaca', 'alphas', 'alpine',
    'alters', 'always', 'amalgam', 'amateur', 'ambient', 'ambush', 'amenity',
    'amends', 'america', 'ammeter', 'ammonia', 'amnesia', 'amnesty', 'amoeba',
    'amoral', 'amount', 'amphora', 'ample', 'amplify', 'amusing', 'analogy',
    'analyst', 'analyze', 'anarchy', 'anatomy', 'anchor', 'ancient', 'anemia',
    'anemone', 'angelic', 'angers', 'angina', 'angled', 'angler', 'angles',
    'angora', 'anguish', 'angular', 'aniline', 'animals', 'animate', 'anime',
    'anklet', 'annals', 'anneal', 'annex', 'annual', 'annuity', 'anode',
    'anoint', 'anomaly', 'answer', 'antacid', 'antelope', 'antenna', 'anthem',
    'anthill', 'anthrax', 'antigen', 'antique', 'antler', 'anvil', 'anybody',
    'anyhow', 'anyone', 'anyway', 'aorta', 'apache', 'apart', 'apathy',
    'aperture', 'aphids', 'apiece', 'apnea', 'apogee', 'apology', 'apostle',
    'appall', 'apparel', 'appeal', 'appear', 'appease', 'append', 'applaud',
    'apple', 'applied', 'applies', 'appoint', 'approve', 'apricot', 'apron',
    'aqua', 'aquatic', 'arabic', 'arable', 'arbiter', 'arbor', 'arcade',
    'archer', 'arctic', 'ardent', 'ardor', 'arena', 'argue', 'argyle',
    'arid', 'aries', 'arise', 'arisen', 'armada', 'armband', 'armchair',
    'armed', 'armful', 'armies', 'armlet', 'armoire', 'armor', 'armpit',
    'aroma', 'arose', 'around', 'arouse', 'arrange', 'array', 'arrest',
    'arrive', 'arrow', 'arsenal', 'arsenic', 'arson', 'artery', 'artful',
    'article', 'artist', 'ascend', 'ascent', 'ascii', 'ascot', 'ascribe',
    'aseptic', 'ashamed', 'ashen', 'ashes', 'ashore', 'asian', 'aside',
    'asleep', 'aspect', 'aspire', 'assail', 'assault', 'assent', 'assert',
    'assess', 'assign', 'assist', 'assume', 'assure', 'asthma', 'astral',
    'astray', 'astute', 'asylum', 'athens', 'athlete', 'atlas', 'atomic',
    'atrium', 'attach', 'attack', 'attain', 'attend', 'attic', 'attire',
    'attune', 'auburn', 'auction', 'audible', 'audit', 'augment', 'august',
    'aurora', 'austere', 'author', 'autism', 'autumn',
  ];
}
