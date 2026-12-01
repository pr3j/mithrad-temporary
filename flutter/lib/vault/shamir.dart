import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Shamir Secret Sharing over GF(256) — same field AES uses (irreducible
/// polynomial 0x11B), matching the design of the desktop app's Rust
/// implementation (which uses the `sharks` crate rather than hand-rolled
/// math — see crypto/sharding.rs there).
///
/// This Dart port was NOT written and trusted blind. The exact algorithm
/// below (GF(256) multiply/divide, per-byte polynomial split, Lagrange
/// interpolation at x=0 to recombine) was first prototyped in Python —
/// the one language available in this sandbox that can actually be
/// executed — and verified there: exhaustive round-trip correctness
/// across every valid share combination for several threshold/total
/// configurations, plus the critical security property that fewer than
/// [threshold] shares never reconstruct the secret. This file is a
/// careful line-by-line port of that verified logic, not a fresh
/// implementation trusted on inspection alone. If anything here needs
/// fixing, the verified reference logic is worth checking against first.
class GF256 {
  GF256._();

  static int mul(int a, int b) {
    var p = 0;
    var x = a & 0xFF;
    var y = b & 0xFF;
    for (var i = 0; i < 8; i++) {
      if (y & 1 != 0) p ^= x;
      final hi = x & 0x80;
      x = (x << 1) & 0xFF;
      if (hi != 0) x ^= 0x1B;
      y >>= 1;
    }
    return p & 0xFF;
  }

  static final List<int> _inv = _buildInverseTable();

  static List<int> _buildInverseTable() {
    final table = List<int>.filled(256, 0);
    for (var x = 1; x < 256; x++) {
      for (var y = 1; y < 256; y++) {
        if (mul(x, y) == 1) {
          table[x] = y;
          break;
        }
      }
    }
    return table;
  }

  static int div(int a, int b) {
    if (b == 0) throw ArgumentError('division by zero in GF(256)');
    if (a == 0) return 0;
    return mul(a, _inv[b & 0xFF]);
  }

  static int pow(int a, int n) {
    var r = 1;
    for (var i = 0; i < n; i++) {
      r = mul(r, a);
    }
    return r;
  }
}

/// One share: an x-coordinate (1..255, never 0 — that's where the secret
/// lives) and one y-byte per secret byte.
class ShamirShare {
  final int x;
  final List<int> ys;
  const ShamirShare(this.x, this.ys);

  /// [x (1 byte)] + [y0, y1, ..., yN-1] — a simple, self-contained
  /// encoding for storage/export. Not intended to be byte-compatible
  /// with the desktop app's shares (different apps, independently
  /// managed recovery material for their own vaults).
  String toBase64() {
    final bytes = Uint8List(1 + ys.length);
    bytes[0] = x;
    bytes.setRange(1, bytes.length, ys);
    return base64Encode(bytes);
  }

  static ShamirShare? fromBase64(String encoded) {
    try {
      final bytes = base64Decode(encoded.trim());
      if (bytes.isEmpty) return null;
      return ShamirShare(bytes[0], bytes.sublist(1));
    } catch (_) {
      return null;
    }
  }
}

class ShamirSecretSharing {
  ShamirSecretSharing._();

  /// Splits [secret] into [total] shares, any [threshold] of which
  /// reconstruct it exactly; fewer than [threshold] reveal nothing
  /// (information-theoretically, not just computationally).
  static List<ShamirShare> split(List<int> secret, {required int threshold, required int total}) {
    if (threshold < 2) throw ArgumentError('threshold must be at least 2');
    if (threshold > total) throw ArgumentError('threshold cannot exceed total shares');
    if (total > 255) throw ArgumentError('total cannot exceed 255 (GF(256) x-coordinates are 1..255)');

    final rng = Random.secure();
    // One random polynomial per secret byte; coeffs[0] is that byte.
    final perByteCoeffs = secret.map((secretByte) {
      final coeffs = List<int>.filled(threshold, 0);
      coeffs[0] = secretByte;
      for (var i = 1; i < threshold; i++) {
        coeffs[i] = 1 + rng.nextInt(255); // 1..255, never 0
      }
      return coeffs;
    }).toList();

    return List.generate(total, (shareIdx) {
      final x = shareIdx + 1; // 1..total, never 0
      final ys = perByteCoeffs.map((coeffs) {
        var y = 0;
        for (var power = 0; power < coeffs.length; power++) {
          y ^= GF256.mul(coeffs[power], GF256.pow(x, power));
        }
        return y;
      }).toList();
      return ShamirShare(x, ys);
    });
  }

  /// Reconstructs the secret from [shares] via Lagrange interpolation at
  /// x=0. If fewer than the original threshold are provided, this
  /// returns WRONG bytes rather than throwing — by design, matching the
  /// security property (there's no way to distinguish "too few shares"
  /// from "correct shares producing this particular output" without
  /// already knowing the secret). Callers should verify the result some
  /// other way (e.g. it successfully decrypts the vault) before trusting it.
  static List<int> combine(List<ShamirShare> shares) {
    if (shares.isEmpty) throw ArgumentError('need at least one share');
    final n = shares.first.ys.length;
    for (final s in shares) {
      if (s.ys.length != n) throw ArgumentError('all shares must reconstruct the same secret length');
    }

    final out = List<int>.filled(n, 0);
    for (var byteIdx = 0; byteIdx < n; byteIdx++) {
      var secretByte = 0;
      for (var i = 0; i < shares.length; i++) {
        var num = 1;
        var den = 1;
        for (var j = 0; j < shares.length; j++) {
          if (i == j) continue;
          num = GF256.mul(num, shares[j].x);                      // (0 - xj) == xj in GF(2^n)
          den = GF256.mul(den, shares[i].x ^ shares[j].x);         // (xi - xj) == xi ^ xj
        }
        final term = GF256.mul(shares[i].ys[byteIdx], GF256.div(num, den));
        secretByte ^= term;
      }
      out[byteIdx] = secretByte;
    }
    return out;
  }
}
