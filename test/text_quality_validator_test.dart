import 'dart:convert';

import 'package:cosmeticos_hg_reportes/services/text_quality_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('acepta UTF-8 válido, tildes y nombres propios', () {
    final issues = validateTextContent(
      'valid.dart',
      utf8.encode("const text = 'Número de factura: José Ñahui';"),
    );
    expect(issues, isEmpty);
  });

  test('detecta UTF-8 inválido con ruta y línea', () {
    final issues = validateTextContent('invalid.dart', [0x63, 0xC3, 0x28]);
    expect(issues.single.path, 'invalid.dart');
    expect(issues.single.description, contains('UTF-8 inválido'));
  });

  test('detecta mojibake, reemplazo y ortografía visible', () {
    final issues = validateTextContent(
      'visible.dart',
      utf8.encode("Text('histÃ³rico'); Text('Numero de factura');\n\uFFFD"),
    );
    expect(issues.map((issue) => issue.description), contains('mojibake de ó'));
    expect(issues.map((issue) => issue.description),
        contains('carácter de reemplazo U+FFFD no intencional'));
    expect(issues.map((issue) => issue.description),
        contains('Debe escribirse «número de factura».'));
  });

  test('no acusa identificadores técnicos ni ortografía no visible', () {
    final issues = validateTextContent(
      'technical.dart',
      utf8.encode("const identificacion = 'estadisticas_screen.dart';"),
    );
    expect(issues, isEmpty);
  });
}
