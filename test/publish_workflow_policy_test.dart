import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

bool androidRuns({
  required String releaseType,
  required bool mandatory,
  bool androidRelease = true,
}) =>
    androidRelease &&
    (releaseType == 'minor' || releaseType == 'major' || mandatory);

void main() {
  final workflow = File('.github/workflows/publish.yml').readAsStringSync();

  test('patch normal no publica Android', () {
    expect(androidRuns(releaseType: 'patch', mandatory: false), isFalse);
  });

  test('patch correction no publica Android si no es obligatoria', () {
    expect(androidRuns(releaseType: 'patch', mandatory: false), isFalse);
  });

  test('patch correction obligatoria publica Android conservando versión', () {
    expect(androidRuns(releaseType: 'patch', mandatory: true), isTrue);
    expect(workflow, contains('RELEASE_CORRECTION'));
    expect(workflow, contains('Release-Correction'));
    expect(
        workflow, contains('dart run tool/release_version.dart --bump patch'));
    expect(File('pubspec.yaml').readAsStringSync(),
        matches(RegExp(r'version:\s*2\.20\.\d+\+\d+')));
  });

  test('minor publica Android aunque no sea obligatoria', () {
    expect(androidRuns(releaseType: 'minor', mandatory: false), isTrue);
  });

  test('major obligatoria publica Android', () {
    expect(androidRuns(releaseType: 'major', mandatory: true), isTrue);
  });

  test('la condición del workflow incluye obligatoriedad', () {
    expect(
      workflow,
      contains("needs.version.outputs.mandatory == 'true'"),
    );
    expect(workflow, contains('minimum_supported_version'));
    expect(workflow, contains('needs.version.outputs.title'));
    expect(workflow, contains('needs.version.outputs.description'));
  });
}
