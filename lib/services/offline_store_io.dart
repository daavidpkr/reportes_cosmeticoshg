import 'dart:io';
import 'package:path_provider/path_provider.dart';

Future<File> _file(String key) async {
  final directory = await getApplicationSupportDirectory();
  return File('${directory.path}${Platform.pathSeparator}$key.json');
}

Future<String?> readOfflineValue(String key) async {
  final file = await _file(key);
  return file.existsSync() ? file.readAsString() : null;
}

Future<void> writeOfflineValue(String key, String value) async {
  final file = await _file(key);
  await file.parent.create(recursive: true);
  final temporary = File('${file.path}.tmp');
  await temporary.writeAsString(value, flush: true);
  await temporary.rename(file.path);
}

Future<void> deleteOfflineValue(String key) async {
  final file = await _file(key);
  if (file.existsSync()) await file.delete();
}
