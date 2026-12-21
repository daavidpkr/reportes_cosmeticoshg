import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cosmeticos_hg_reportes/services/diagnostic_logger.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await DiagnosticLogger.instance.initialize(
      packageInfoLoader: () async => PackageInfo(
        appName: 'Cosméticos HG',
        packageName: 'com.example.reportes_cosmeticoshg',
        version: '9.8.7',
        buildNumber: '987',
      ),
    );
    await DiagnosticLogger.instance.setScope(
      userId: 'user-123456789',
      organizationId: 'org-987654321',
    );
    await DiagnosticLogger.instance.clear();
  });

  test('usa metadata simulada real en diagnóstico y cabecera exportada',
      () async {
    await DiagnosticLogger.instance.warning('Prueba', 'version');
    final entry = DiagnosticLogger.instance.entries.single;
    expect(entry.appVersion, '9.8.7');
    expect(entry.build, 987);
    expect(
        DiagnosticLogger.instance.exportText(), contains('9.8.7 | Build: 987'));
  });

  test('sanitiza secretos y datos personales en el registro exportado',
      () async {
    await DiagnosticLogger.instance.error(
      'Prueba',
      'email ana@example.com token=super-secret Bearer abc.def.ghi',
      context: {'ruc': '1799999999001', 'password': 'clave'},
    );
    final text = DiagnosticLogger.instance.exportText();
    expect(text, isNot(contains('ana@example.com')));
    expect(text, isNot(contains('super-secret')));
    expect(text, isNot(contains('abc.def.ghi')));
    expect(text, isNot(contains('1799999999001')));
    expect(text, isNot(contains('clave')));
  });

  test('deduplica eventos equivalentes e incrementa repeticiones', () async {
    await DiagnosticLogger.instance
        .warning('XML', 'Archivo invalido', code: 'xml_invalid');
    await DiagnosticLogger.instance
        .warning('XML', 'Archivo invalido', code: 'xml_invalid');
    expect(DiagnosticLogger.instance.entries, hasLength(1));
    expect(DiagnosticLogger.instance.entries.single.repetitions, 2);
  });

  test('ignora el cierre normal de Realtime', () async {
    await DiagnosticLogger.instance.error(
        'Realtime', 'RealtimeCloseEvent(code: 1000, reason: \'\')',
        code: '1000');
    expect(DiagnosticLogger.instance.entries, isEmpty);
  });

  test('las reglas deterministas proponen soluciones tecnicas', () {
    expect(
        DiagnosticSolutions.forEvent(
            code: 'timeout', module: 'Sync', message: 'timeout'),
        contains('conexi'));
    expect(
        DiagnosticSolutions.forEvent(
            code: 'xml_invalid',
            module: 'Importacion XML',
            message: 'invalido'),
        contains('XML/ZIP'));
  });
}
