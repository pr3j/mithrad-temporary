import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';
import '../crypto/crypto_service_provider.dart';

/// Attachments used to be raw copies of whatever the person picked,
/// sitting unencrypted in the app's storage — same category of problem
/// the vault file itself had. This fixes both halves: convert to WebP
/// (Android encodes it via the fast native system API, no slow
/// third-party path on the primary target platform) so attachments stay
/// small and backupable, and encrypt the result with the vault's own
/// master key so it's no more exposed than any other vault data.
class AttachmentService {
  AttachmentService._();

  /// Reads [sourcePath], compresses it to WebP, encrypts the result under
  /// [masterKey], and writes it to a new file under this vault's
  /// attachments directory. Returns the encrypted file's path and final
  /// byte size. Falls back to the original bytes (still encrypted, just
  /// not WebP-converted) if compression fails or the source isn't an
  /// image WebP can represent — never lose the attachment over a
  /// compression hiccup.
  static Future<({String path, int size})> importAndEncrypt({
    required String sourcePath,
    required List<int> masterKey,
    required String entryId,
    int quality = 82,
  }) async {
    final srcFile = File(sourcePath);
    final rawBytes = await srcFile.readAsBytes();

    Uint8List toStore;
    try {
      final compressed = await FlutterImageCompress.compressWithList(
        rawBytes,
        format: CompressFormat.webp,
        quality: quality,
      );
      // Only keep the compressed result if it's actually smaller —
      // already-tiny or already-well-compressed sources sometimes aren't
      // helped by re-encoding, and there's no reason to store a bigger file.
      toStore = compressed.length < rawBytes.length ? compressed : rawBytes;
    } catch (_) {
      // Not an image WebP can encode (or the platform path threw) — keep
      // the original bytes rather than fail the whole attachment.
      toStore = rawBytes;
    }

    final crypto = CryptoServiceProvider.instance;
    final enc = await crypto.encrypt(key: masterKey, plaintext: toStore);

    final dir = await getApplicationDocumentsDirectory();
    final attDir = Directory('${dir.path}/attachments/$entryId');
    if (!await attDir.exists()) await attDir.create(recursive: true);

    final nonceLen = enc['nonce']!.length;
    final w = BytesBuilder();
    w.add(utf8.encode('MATT'));
    w.addByte(nonceLen & 0xFF);
    w.add(enc['nonce']!);
    w.add(enc['ciphertext']!);

    final destFile = File('${attDir.path}/${DateTime.now().microsecondsSinceEpoch}.enc');
    await destFile.writeAsBytes(w.toBytes(), flush: true);

    return (path: destFile.path, size: w.toBytes().length);
  }

  /// Decrypts an attachment file written by [importAndEncrypt] back into
  /// raw (WebP, usually) image bytes ready for Image.memory. Returns null
  /// — never throws — on any failure, so a broken/missing attachment
  /// shows a placeholder instead of crashing the screen.
  static Future<Uint8List?> decrypt({
    required String encryptedPath,
    required List<int> masterKey,
  }) async {
    try {
      final file = File(encryptedPath);
      if (!await file.exists()) return null;
      final data = await file.readAsBytes();
      if (data.length < 9 || String.fromCharCodes(data.sublist(0, 4)) != 'MATT') return null;
      var o = 4;
      final nonceLen = data[o]; o += 1;
      if (data.length < o + nonceLen) return null;
      final nonce = data.sublist(o, o + nonceLen); o += nonceLen;
      final ciphertext = data.sublist(o);

      final crypto = CryptoServiceProvider.instance;
      final plaintext = await crypto.decrypt(key: masterKey, nonce: nonce, ciphertext: ciphertext);
      return Uint8List.fromList(plaintext);
    } catch (_) {
      return null;
    }
  }
}
