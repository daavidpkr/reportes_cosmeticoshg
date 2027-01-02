import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('service worker resuelve el shell dentro de su propio scope', () {
    final source = File('web/offline_service_worker.js').readAsStringSync();

    expect(source, contains('new URL("./", self.registration.scope'));
    expect(source, contains('new URL(path, SCOPE_URL)'));
    expect(source, contains('new URL("./index.html", SCOPE_URL)'));
    expect(source, contains('__MAIN_BUNDLE__'));
    expect(source, contains('__BOOTSTRAP_BUNDLE__'));
    expect(source, isNot(contains('"/index.html"')));
    expect(source, isNot(contains('"/main.dart.js"')));
  });

  test('service worker no aborta la instalación por recursos opcionales', () {
    final source = File('web/offline_service_worker.js').readAsStringSync();

    expect(source, contains('if (response.ok) await cache.put(url, response);'));
    expect(source, contains('Optional resources must not prevent the worker from installing.'));
    expect(source, contains('caches.match(request, { ignoreSearch: true })'));
    expect(source, isNot(contains('cache.addAll(APP_SHELL)')));
  });
}
