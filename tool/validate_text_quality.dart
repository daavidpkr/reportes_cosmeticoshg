import 'dart:io';

import 'package:cosmeticos_hg_reportes/services/text_quality_validator.dart';

const _excludedDirectories = {
  '.dart_tool',
  '.git',
  'build',
  'node_modules',
  'coverage',
  'android/.gradle',
  'ios/Pods',
  'supabase/.temp',
};
const _binaryExtensions = {
  '.apk',
  '.aab',
  '.png',
  '.jpg',
  '.jpeg',
  '.gif',
  '.ico',
  '.webp',
  '.pdf',
  '.zip',
  '.jar',
  '.keystore',
  '.jks',
  '.pyd',
  '.pyc',
  '.dll',
  '.exe',
  '.so',
  '.dylib',
  '.woff',
  '.woff2',
  '.ttf',
  '.otf',
};

void main() {
  final root = Directory.current;
  final issues = <TextQualityIssue>[];
  for (final entity in root.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) {
      continue;
    }
    final relative =
        entity.path.substring(root.path.length + 1).replaceAll('\\', '/');
    if (_excludedDirectories.any((directory) =>
        relative == directory || relative.startsWith('$directory/'))) {
      continue;
    }
    if (_binaryExtensions.contains(_extension(relative))) {
      continue;
    }
    if (relative == 'lib/services/text_quality_validator.dart' ||
        relative == 'tool/validate_text_quality.dart' ||
        relative == 'test/text_quality_validator_test.dart') {
      continue;
    }
    issues.addAll(validateTextContent(relative, entity.readAsBytesSync()));
  }
  if (issues.isEmpty) {
    stdout.writeln('Validación UTF-8 y calidad lingüística: OK');
    return;
  }
  for (final issue in issues) {
    stdout.writeln(issue);
  }
  stderr.writeln(
      'Validación UTF-8 y calidad lingüística: ${issues.length} problema(s).');
  exitCode = 1;
}

String _extension(String path) =>
    path.contains('.') ? '.${path.split('.').last.toLowerCase()}' : '';
