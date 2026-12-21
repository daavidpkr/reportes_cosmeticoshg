import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reportes_ventas queries never request canonical invoice columns', () {
    final source =
        File('lib/services/supabase_reportes_service.dart').readAsStringSync();
    final queries = RegExp(
      r"\.from\('reportes_ventas'\)(.*?)(?=\.from\(|$)",
      dotAll: true,
    ).allMatches(source).map((match) => match.group(1)!.toLowerCase());

    for (final query in queries) {
      expect(query, isNot(contains('select(\'venta')));
      expect(query, isNot(contains('select(\'operational_status')));
      expect(query, isNot(contains('venta,operational_status')));
    }
  });
}
