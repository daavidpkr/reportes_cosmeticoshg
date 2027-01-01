import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';

Database? _database;
final _store = StoreRef<String, Map<String, dynamic>>('offline_records');

Future<Database> _open() async {
  if (_database != null) return _database!;
  final directory = await getApplicationSupportDirectory();
  final path =
      '${directory.path}${Platform.pathSeparator}cosmeticos_hg_offline_v2.db';
  await directory.create(recursive: true);
  return _database = await databaseFactoryIo.openDatabase(path);
}

Future<Map<String, dynamic>?> readOfflineRecord(String key) async {
  final database = await _open();
  final value = await _store.record(key).get(database);
  return value == null ? null : Map<String, dynamic>.from(value);
}

Future<List<Map<String, dynamic>>> readOfflineRecordsByPrefix(
    String prefix) async {
  final database = await _open();
  final records = await _store.find(database);
  return records
      .where((record) => record.key.startsWith(prefix))
      .map((record) => Map<String, dynamic>.from(record.value))
      .toList();
}

Future<void> writeOfflineRecord(String key, Map<String, dynamic> value) async {
  final database = await _open();
  await database.transaction((transaction) async {
    await _store.record(key).put(transaction, Map<String, dynamic>.from(value));
  });
}

Future<void> deleteOfflineRecord(String key) async {
  final database = await _open();
  await database.transaction((transaction) async {
    await _store.record(key).delete(transaction);
  });
}

Future<void> closeOfflineDatabase() async {
  await _database?.close();
  _database = null;
}
