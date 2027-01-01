Future<Map<String, dynamic>?> readOfflineRecord(String key) async => null;
Future<List<Map<String, dynamic>>> readOfflineRecordsByPrefix(
        String prefix) async =>
    const [];

Future<void> writeOfflineRecord(String key, Map<String, dynamic> value) async {
  throw UnsupportedError('El almacenamiento local no está disponible.');
}

Future<void> deleteOfflineRecord(String key) async {}
Future<void> closeOfflineDatabase() async {}
