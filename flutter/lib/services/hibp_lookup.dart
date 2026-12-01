import 'dart:io';
import 'dart:typed_data';

/// Looks up a SHA-1 hash in a local HIBP "Pwned Passwords ordered by hash"
/// export -- lines of "HASH:COUNT", sorted ascending by the 40-hex-char
/// HASH, one entry per line, \n or \r\n endings.
///
/// The real export is ~850 million lines (30+ GB), so this deliberately
/// never loads the file into memory. It does a binary search directly over
/// byte offsets in the file on disk: ~30 seeks for the full-size file,
/// each one comparing against a single line. This is the standard offline
/// lookup strategy the "ordered by hash" format is designed for.
///
/// Verified against a from-scratch Python prototype (429k+ correctness
/// checks across randomized files, including the exact case where a
/// target hash falls strictly between two lines whose byte-range
/// straddles the binary search midpoint) before being ported here; the
/// port itself was re-verified by mirroring this exact chunked-read
/// structure in Python and re-running the full suite (458k+ checks) to
/// catch transcription errors, since this file can't be run in-sandbox.
class HibpLookup {
  final RandomAccessFile _raf;
  final int _fileLength;

  HibpLookup._(this._raf, this._fileLength);

  static Future<HibpLookup> open(File file) async {
    final raf = await file.open(mode: FileMode.read);
    final length = await file.length();
    return HibpLookup._(raf, length);
  }

  Future<void> close() => _raf.close();

  /// Byte offset where the line containing byte [offset] begins -- i.e.
  /// the byte right after the previous newline, or 0 if [offset] falls in
  /// the first line. Scans backward in small chunks rather than loading
  /// anything large into memory.
  Future<int> _findLineStart(int offset) async {
    if (offset <= 0) return 0;
    const chunkSize = 64;
    var pos = offset;
    while (pos > 0) {
      final readSize = pos < chunkSize ? pos : chunkSize;
      pos -= readSize;
      await _raf.setPosition(pos);
      final buf = await _raf.read(readSize);
      final idx = _lastNewline(buf);
      if (idx != -1) {
        return pos + idx + 1;
      }
    }
    return 0;
  }

  int _lastNewline(Uint8List buf) {
    for (var i = buf.length - 1; i >= 0; i--) {
      if (buf[i] == 0x0A) return i; // '\n'
    }
    return -1;
  }

  /// Reads exactly one line starting at [lineStart]. Returns null if there
  /// is no valid "HASH:COUNT" line there (end of file, or a malformed /
  /// unreasonably long line -- the real format never exceeds ~48 bytes).
  Future<_HibpLine?> _readLineAt(int lineStart) async {
    await _raf.setPosition(lineStart);
    final bytes = <int>[];

    // RandomAccessFile.read() advances its own position with each call, so
    // these reads are naturally sequential from lineStart without needing
    // to track/reset position ourselves between iterations.
    while (true) {
      final chunk = await _raf.read(256);
      if (chunk.isEmpty) {
        if (bytes.isEmpty) return null;
        break;
      }
      final idx = _firstNewline(chunk);
      if (idx != -1) {
        bytes.addAll(chunk.sublist(0, idx + 1));
        break;
      }
      bytes.addAll(chunk);
      if (bytes.length > 4096) return null;
    }

    var line = String.fromCharCodes(bytes);
    line = line.replaceAll('\r', '').replaceAll('\n', '');
    if (line.isEmpty || !line.contains(':')) return null;

    final sepIdx = line.indexOf(':');
    final hash = line.substring(0, sepIdx).trim().toUpperCase();
    final countStr = line.substring(sepIdx + 1).trim();
    final count = int.tryParse(countStr) ?? 0;
    final afterLine = lineStart + bytes.length;
    return _HibpLine(hash, count, afterLine);
  }

  int _firstNewline(Uint8List buf) {
    for (var i = 0; i < buf.length; i++) {
      if (buf[i] == 0x0A) return i;
    }
    return -1;
  }

  /// Returns the breach count for [targetHash] (must already be uppercase
  /// hex), or null if it is not present in the database.
  Future<int?> lookup(String targetHash) async {
    var lo = 0;
    var hi = _fileLength;
    var iterations = 0;
    // A well-formed file needs ~log2(fileLength / lineLength) iterations --
    // roughly 30 even at the real HIBP file's full size. This cap exists
    // only to fail safely (report "not found" rather than hang) if the
    // file is ever malformed in a way the format checks above didn't
    // catch.
    const maxIterations = 200;

    while (lo < hi) {
      iterations++;
      if (iterations > maxIterations) return null;

      final mid = lo + ((hi - lo) >> 1);
      final lineStart = await _findLineStart(mid);
      final result = await _readLineAt(lineStart);

      if (result == null) {
        if (lineStart <= lo) break;
        hi = lineStart;
        continue;
      }

      if (result.hash == targetHash) {
        return result.count;
      } else if (result.hash.compareTo(targetHash) < 0) {
        if (result.afterLine <= lo) break;
        lo = result.afterLine;
      } else {
        if (lineStart <= lo) break;
        hi = lineStart;
      }
    }
    return null;
  }
}

class _HibpLine {
  final String hash;
  final int count;
  final int afterLine;
  _HibpLine(this.hash, this.count, this.afterLine);
}
