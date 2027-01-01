import 'package:cosmeticos_hg_reportes/services/offline_confirmed_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rechaza ámbitos incompletos y separa organizaciones', () async {
    const invalid = OfflineCacheScope(
      projectId: 'project',
      userId: '',
      organizationId: 'org-a',
    );
    expect(invalid.isValid, isFalse);
    await expectLater(
      OfflineConfirmedCache.instance.replace(
        entity: 'reports',
        scope: invalid,
        items: const [],
        complete: true,
      ),
      throwsArgumentError,
    );
  });

  test('la identidad del ámbito cambia entre organizaciones', () {
    const first = OfflineCacheScope(
      projectId: 'project',
      userId: 'user',
      organizationId: 'org-a',
    );
    const second = OfflineCacheScope(
      projectId: 'project',
      userId: 'user',
      organizationId: 'org-b',
    );
    expect(first.fingerprint, isNot(second.fingerprint));
  });
}
