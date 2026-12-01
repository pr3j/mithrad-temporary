import 'package:flutter/services.dart';

class ImportExportService {
  static const _channel = MethodChannel('com.mithrad.mithrad/file_picker');

  static final ImportExportService instance = ImportExportService._();

  ImportExportService._();

  Future<String?> pickFile() async {
    try {
      return await _channel.invokeMethod<String>('pickFile');
    } on PlatformException catch (e) {
      if (e.code == 'CANCELLED') return null;
      rethrow;
    } catch (_) {
      return null;
    }
  }

  Future<String?> exportFile(String filename, String content) async {
    try {
      return await _channel.invokeMethod<String>('exportFile', {
        'filename': filename,
        'content': content,
      });
    } on PlatformException catch (e) {
      if (e.code == 'CANCELLED') return null;
      rethrow;
    } catch (_) {
      return null;
    }
  }

  Future<String?> pickImage() async {
    try {
      return await _channel.invokeMethod<String>('pickImage');
    } on PlatformException catch (e) {
      if (e.code == 'CANCELLED') return null;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> openFile(String path) async {
    try {
      return await _channel.invokeMethod<bool>('openFile', {'path': path}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
    } catch (_) {
      return false;
    }
  }
}
