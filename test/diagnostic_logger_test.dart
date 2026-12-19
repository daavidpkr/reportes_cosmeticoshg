import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cosmeticos_hg_reportes/services/diagnostic_logger.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await DiagnosticLogger.instance.initialize();
    await DiagnosticLogger.instance.setScope(
      userId: 'user-123456789',
      organizationId: 'org-987654321',
    );
    await DiagnosticLogger.instance.clear();
  });

  test('expone la versión y build actuales en cada diagnóstico', () async {
    await DiagnosticLogger.instance.warning('Prueba', 'versión');
    final entry = DiagnosticLogger.instance.entries.single;
    expect(entry.appVersion, '2.6.2');
    expect(entry.build, 36);
    expect(DiagnosticLogger.instance.exportText(),
        contains('Versión: 2.6.2 | Build: 36'));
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
        .warning('XML', 'Archivo inválido', code: 'xml_invalid');
    await DiagnosticLogger.instance
        .warning('XML', 'Archivo inválido', code: 'xml_invalid');
    expect(DiagnosticLogger.instance.entries, hasLength(1));
    expect(DiagnosticLogger.instance.entries.single.repetitions, 2);
  });

  test('ignora el cierre normal de Realtime', () async {
    await DiagnosticLogger.instance.error(
        'Realtime', 'RealtimeCloseEvent(code: 1000, reason: \'\')',
        code: '1000');
    expect(DiagnosticLogger.instance.entries, isEmpty);
  });

  test('las reglas deterministas proponen soluciones técnicas', () {
    expect(
        DiagnosticSolutions.forEvent(
            code: 'timeout', module: 'Sync', message: 'timeout'),
        contains('conexión'));
    expect(
        DiagnosticSolutions.forEvent(
            code: 'xml_invalid',
            module: 'Importación XML',
            message: 'inválido'),
        contains('XML/ZIP'));
  });
}
