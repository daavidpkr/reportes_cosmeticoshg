import 'dart:convert';

class TextQualityIssue {
  const TextQualityIssue({
    required this.path,
    required this.line,
    required this.description,
  });

  final String path;
  final int line;
  final String description;

  @override
  String toString() => '$path:$line: $description';
}

const _mojibakePatterns = <String, String>{
  '\u00c3\u0192\u00c2\u00a1': 'mojibake de á (doble conversión)',
  '\u00c3\u0192\u00c2\u00a9': 'mojibake de é (doble conversión)',
  '\u00c3\u0192\u00c2\u00ad': 'mojibake de í (doble conversión)',
  '\u00c3\u0192\u00c2\u00b3': 'mojibake de ó (doble conversión)',
  '\u00c3\u0192\u00c2\u00ba': 'mojibake de ú (doble conversión)',
  '\u00c3\u0192\u00c2\u00b1': 'mojibake de ñ (doble conversión)',
  '\u00c3\u0192\u00c2\u00bc': 'mojibake de ü (doble conversión)',
  '\u00c3\u00a1': 'mojibake de á',
  '\u00c3\u00a9': 'mojibake de é',
  '\u00c3\u00ad': 'mojibake de í',
  '\u00c3\u00b3': 'mojibake de ó',
  '\u00c3\u00ba': 'mojibake de ú',
  '\u00c3\u00b1': 'mojibake de ñ',
  '\u00c3\u00bc': 'mojibake de ü',
  '\u00c2\u00bf': 'mojibake de ¿',
  '\u00c2\u00a1': 'mojibake de ¡',
  '\u00e2\u20ac\u2122': 'mojibake de apóstrofo',
  '\u00e2\u20ac\u0153': 'mojibake de comillas',
  '\u00e2\u20ac\u201d': 'mojibake de raya',
};

const _visibleOrthography = <String, String>{
  'historico': 'Debe escribirse «histórico».',
  'numero de factura': 'Debe escribirse «número de factura».',
  'anulacion': 'Debe escribirse «anulación».',
  'configuracion': 'Debe escribirse «configuración».',
  'busqueda general': 'Debe escribirse «búsqueda general».',
  'sincronizacion': 'Debe escribirse «sincronización».',
  'metodo de pago': 'Debe escribirse «método de pago».',
  'nota de credito': 'Debe escribirse «nota de crédito».',
  'proximo cobro': 'Debe escribirse «próximo cobro».',
  'anadir abono': 'Debe escribirse «añadir abono».',
  'fecha de emision': 'Debe escribirse «fecha de emisión».',
  'informacion': 'Debe escribirse «información».',
  'estadisticas': 'Debe escribirse «estadísticas».',
  'identificacion': 'Debe escribirse «identificación».',
  'telefono': 'Debe escribirse «teléfono».',
  'dia de pago': 'Debe escribirse «día de pago».',
  'mas opciones': 'Debe escribirse «más opciones».',
  'seleccion': 'Debe escribirse «selección».',
  'edicion': 'Debe escribirse «edición».',
  'confirmacion': 'Debe escribirse «confirmación».',
};

List<TextQualityIssue> validateTextContent(
  String path,
  List<int> bytes, {
  bool checkOrthography = true,
}) {
  final issues = <TextQualityIssue>[];
  late final String text;
  try {
    text = utf8.decode(bytes, allowMalformed: false);
  } on FormatException catch (error) {
    return [
      TextQualityIssue(
          path: path, line: 1, description: 'UTF-8 inválido: $error')
    ];
  }

  final lines = text.split('\n');
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index];
    if (line.contains('\uFFFD')) {
      issues.add(TextQualityIssue(
        path: path,
        line: index + 1,
        description: 'carácter de reemplazo U+FFFD no intencional',
      ));
    }
    for (final entry in _mojibakePatterns.entries) {
      if (line.contains(entry.key)) {
        issues.add(TextQualityIssue(
          path: path,
          line: index + 1,
          description: entry.value,
        ));
      }
    }
    if (checkOrthography &&
        (line.contains('Text(') ||
            line.contains('Text.rich') ||
            line.contains('labelText:') ||
            line.contains('tooltip:') ||
            line.contains('hintText:') ||
            line.contains('title:') ||
            line.contains('message:'))) {
      final literals = <RegExpMatch>[
        ...RegExp(r"'[^']*'").allMatches(line),
        ...RegExp(r'"[^"]*"').allMatches(line),
      ];
      for (final literal in literals.map((match) =>
          match.group(0)!.substring(1, match.group(0)!.length - 1))) {
        final normalized = literal.toLowerCase();
        for (final entry in _visibleOrthography.entries) {
          if (RegExp(
                  r'(^|[^a-záéíóúüñ])' +
                      RegExp.escape(entry.key) +
                      r'([^a-záéíóúüñ]|$)',
                  caseSensitive: false)
              .hasMatch(normalized)) {
            issues.add(TextQualityIssue(
              path: path,
              line: index + 1,
              description: entry.value,
            ));
          }
        }
      }
    }
  }
  return issues;
}
