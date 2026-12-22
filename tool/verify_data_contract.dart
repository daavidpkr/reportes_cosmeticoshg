import 'dart:io';

const _roots = <String>[
  'lib',
  'test',
  'supabase/migrations',
  'supabase/functions',
  'supabase/verification',
];

final _forbiddenQualified = RegExp(
  r'reportes_ventas\s*\.\s*(?:venta|operational_status)|'
  r'row_data\s*\.\s*(?:venta|operational_status)',
  caseSensitive: false,
);
final _reportSelect = RegExp(
  r'''\.from\(['"]reportes_ventas['"]\)(?:(?!\.from\().)*?\.select\(['"]([^'"]*)['"]\)''',
  caseSensitive: false,
  dotAll: true,
);

void main() {
  final violations = <String>[];
  for (final root in _roots) {
    final directory = Directory(root);
    if (!directory.existsSync()) continue;
    for (final entity in directory.listSync(recursive: true)) {
      if (entity is! File) continue;
      final path = entity.path.replaceAll('\\', '/');
      if (!_isSourceFile(path) || _isDocument(path)) continue;
      if (_isHistoricalPaymentMigration(path) ||
          _isRegressionTest(path) ||
          path.endsWith('verify_canonical_payment_contract.sql')) {
        continue;
      }
      final source = _removeComments(entity.readAsStringSync());
      for (final match in _forbiddenQualified.allMatches(source)) {
        violations
            .add('$path:${_line(source, match.start)}: ${match.group(0)}');
      }
      for (final match in _reportSelect.allMatches(source)) {
        final columns = match.group(1)!.toLowerCase();
        if (RegExp(r'(^|,)\s*(venta|operational_status)\s*(,|$)')
            .hasMatch(columns)) {
          violations.add(
            '$path:${_line(source, match.start)}: reportes_ventas selecta una columna de facturas_maestras',
          );
        }
      }
    }
  }
  if (violations.isNotEmpty) {
    stderr.writeln('Contrato de datos inválido:');
    stderr.writeAll(violations, '\n');
    exitCode = 1;
    return;
  }
  stdout.writeln('Contrato de datos canónico verificado.');
}

bool _isSourceFile(String path) =>
    path.endsWith('.dart') || path.endsWith('.sql') || path.endsWith('.ts');

bool _isDocument(String path) => path.startsWith('docs/');

bool _isRegressionTest(String path) =>
    path.startsWith('test/') && path.contains('columns_regression_test.dart');

bool _isHistoricalPaymentMigration(String path) {
  if (!path.startsWith('supabase/migrations/')) return false;
  final name = path.split('/').last;
  return name.startsWith('20261220100000_') ||
      name.startsWith('20261220100500_');
}

String _removeComments(String source) => source
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .replaceAll(RegExp(r'--[^\r\n]*'), '');

int _line(String source, int offset) =>
    '\n'.allMatches(source.substring(0, offset)).length + 1;
