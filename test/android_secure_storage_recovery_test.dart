import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final root = Directory.current;

  String read(String relativePath) =>
      File('${root.path}${Platform.pathSeparator}$relativePath')
          .readAsStringSync();

  test('la sesión Android tolera almacenamiento cifrado no recuperable', () {
    final service = read('lib/services/profile_session_service.dart');
    final app = read('lib/main.dart');

    expect(service, contains('resetOnError: false'));
    expect(service, contains('PlatformException'));
    expect(service, contains('Future<String?> _readKey'));
    expect(service, contains('Future<void> _deleteKey'));
    expect(service, isNot(contains('deleteAll(')));
    expect(app, contains('No se pudo iniciar la aplicacion'));
    expect(app, contains('Reintentar'));
    expect(app, isNot(contains('error.toString()')));
  });

  test('las copias de Android excluyen solo el almacén cifrado', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    final backup = read('android/app/src/main/res/xml/backup_rules.xml');
    final extraction =
        read('android/app/src/main/res/xml/data_extraction_rules.xml');

    expect(manifest, contains('android:allowBackup="false"'));
    expect(backup, contains('path="FlutterSecureStorage"'));
    expect(extraction, contains('path="FlutterSecureStorage"'));
    expect(extraction, contains('disableIfNoEncryptionCapabilities="true"'));
  });
}
