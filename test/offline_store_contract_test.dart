import 'package:cosmeticos_hg_reportes/services/offline_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const payload = <String, dynamic>{
    'amount': 60,
    'nested': {'b': 2, 'a': 1},
  };

  test('fingerprint es determinista aunque cambie el orden de las claves', () {
    final first = offlineOperationFingerprint(
      userId: 'user-1',
      organizationId: 'org-1',
      entity: 'report_payment',
      requestId: 'request-1',
      payload: payload,
    );
    final second = offlineOperationFingerprint(
      userId: 'user-1',
      organizationId: 'org-1',
      entity: 'report_payment',
      requestId: 'request-1',
      payload: {
        'nested': {'a': 1, 'b': 2},
        'amount': 60
      },
    );
    expect(first, second);
  });

  test('una operación sin ámbito o fingerprint queda en revisión', () {
    final operation = OfflineOperation.fromJson({
      'id': 'legacy-1',
      'user_id': 'user-1',
      'organization_id': '',
      'entity': 'report_payment',
      'request_id': 'request-1',
      'payload': payload,
      'created_at': '2026-01-01T00:00:00Z',
      'state': 'pending',
    });
    expect(operation.state, OfflineOperationState.requiresReview);
    expect(operation.createdAt.year, 2026);
  });

  test('la serialización conserva identidad y estado', () {
    final operation = OfflineOperation(
      id: 'id-1',
      userId: 'user-1',
      organizationId: 'org-1',
      entity: 'report_payment',
      requestId: 'request-1',
      payload: payload,
      createdAt: DateTime.utc(2026, 1, 1),
      state: OfflineOperationState.conflict,
      attempts: 2,
      fingerprint: offlineOperationFingerprint(
        userId: 'user-1',
        organizationId: 'org-1',
        entity: 'report_payment',
        requestId: 'request-1',
        payload: payload,
      ),
      projectId: 'project-1',
      schemaVersion: 2,
    );
    final restored = OfflineOperation.fromJson(operation.toJson());
    expect(restored.requestId, operation.requestId);
    expect(restored.organizationId, operation.organizationId);
    expect(restored.state, OfflineOperationState.conflict);
    expect(restored.schemaVersion, 2);
  });
}
