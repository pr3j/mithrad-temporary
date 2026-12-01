import 'dart:io';
import 'package:path_provider/path_provider.dart';

Future<String> getPublicStorageDir() async {
  final external = await getExternalStorageDirectory();
  if (external != null) {
    final dir = Directory('${external.path}/Mithrad');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/Mithrad');
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir.path;
}

Future<List<File>> listFiles(String ext) async {
  final dirPath = await getPublicStorageDir();
  final dir = Directory(dirPath);
  if (!await dir.exists()) return [];
  return dir.listSync().where((f) =>
      f is File && f.path.toLowerCase().endsWith(ext)).cast<File>().toList()
    ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
}