import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cosmeticos_hg_reportes/services/offline_store.dart';

void main() {
  group('integridad de operaciones financieras pendientes', () {
    const payload = <String, dynamic>{
      'row': {'ref': 'F-1', 'amount': 25.5},
      'payment': {'method': 'cheque', 'check': '001'},
    };

    test('fingerprint is deterministic and binds request content', () {
      final first = offlineOperationFingerprint(
        userId: 'user-1',
        organizationId: 'org-1',
        entity: 'report_payment',
        requestId: 'request-1',
        payload: payload,
      );
      final reordered = offlineOperationFingerprint(
        userId: 'user-1',
        organizationId: 'org-1',
        entity: 'report_payment',
        requestId: 'request-1',
        payload: {
          'payment': {'check': '001', 'method': 'cheque'},
          'row': {'amount': 25.5, 'ref': 'F-1'},
        },
      );
      final changed = offlineOperationFingerprint(
        userId: 'user-1',
        organizationId: 'org-1',
        entity: 'report_payment',
        requestId: 'request-1',
        payload: {
          ...payload,
          'payment': {'method': 'efectivo'},
        },
      );
      expect(first, reordered);
      expect(changed, isNot(first));
    });

    test('legacy operation without fingerprint requires review', () {
      final operation = OfflineOperation.fromJson({
        'id': 'legacy-1',
        'user_id': 'user-1',
        'organization_id': 'org-1',
        'entity': 'report_payment',
        'request_id': 'request-1',
        'payload': payload,
        'created_at': '2026-12-31T00:00:00Z',
        'state': 'pending',
      });
      expect(operation.state, OfflineOperationState.requiresReview);
      expect(operation.fingerprint, isNull);
    });
  });

  test('incremental SQL exposes atomic contracts and preserves alignment', () {
    final sql =
        File('supabase/migrations/20261231100000_atomic_payment_integrity.sql')
            .readAsStringSync();
    expect(sql, contains('enterprise_record_report_payment'));
    expect(sql, contains('record_calendar_payment_atomic'));
    expect(sql, contains('fechas_cheque_abonos = check_dates'));
    expect(sql, contains('atomic_request_fingerprint'));
    expect(sql, contains("raise exception 'request_id_reused'"));
  });
}
