import 'offline_database_stub.dart'
    if (dart.library.io) 'offline_database_io.dart'
    if (dart.library.js_interop) 'offline_database_web.dart';

/// Versioned local database used by confirmed projections and pending work.
/// The implementation is IndexedDB on Web and a durable database file on IO.
class OfflineLocalDatabase {
  OfflineLocalDatabase._();
  static final instance = OfflineLocalDatabase._();

  Future<Map<String, dynamic>?> read(String key) => readOfflineRecord(key);
  Future<List<Map<String, dynamic>>> readPrefix(String prefix) =>
      readOfflineRecordsByPrefix(prefix);
  Future<void> write(String key, Map<String, dynamic> value) =>
      writeOfflineRecord(key, value);
  Future<void> delete(String key) => deleteOfflineRecord(key);
  Future<void> close() => closeOfflineDatabase();
}
