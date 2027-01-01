import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:cosmeticos_hg_reportes/services/offline_confirmed_cache.dart';
import 'package:cosmeticos_hg_reportes/services/offline_database.dart';
import 'package:cosmeticos_hg_reportes/services/offline_download_coordinator.dart';
import 'package:cosmeticos_hg_reportes/services/offline_incremental_sync.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => Directory.systemTemp.path,
  );
  const scope = OfflineCacheScope(
    projectId: 'project',
    userId: 'user',
    organizationId: 'org',
  );

  setUp(() async {
    for (final key in [
      'offline-download:${scope.fingerprint}:invoices_resume_contract_v2',
      'confirmed:invoices_resume_contract_v2:${scope.fingerprint}',
      'confirmed:customers_incremental_contract_v1:${scope.fingerprint}',
    ]) {
      await OfflineLocalDatabase.instance.delete(key);
    }
  });

  test('download resumes from committed checkpoint and deduplicates pages',
      () async {
    final coordinator = OfflineDownloadCoordinator();
    var calls = 0;
    final first = await coordinator.download(
      entity: 'invoices_resume_contract_v2',
      scope: scope,
      loadPage: (cursor, _) async {
        calls++;
        if (calls == 1) {
          return const OfflineDownloadPage(
            items: [
              {'id': '1', 'value': 'first'},
            ],
            nextCursor: 'a',
            hasMore: true,
          );
        }
        throw StateError('interrupted');
      },
    );
    expect(first.complete, isFalse);
    expect(first.downloaded, 1);

    final second = await coordinator.download(
      entity: 'invoices_resume_contract_v2',
      scope: scope,
      loadPage: (cursor, _) async {
        expect(cursor, 'a');
        return const OfflineDownloadPage(
          items: [
            {'id': '1', 'value': 'updated'},
            {'id': '2', 'value': 'second'},
          ],
        );
      },
    );
    expect(second.complete, isTrue);
    final cache = await OfflineConfirmedCache.instance
        .read(entity: 'invoices_resume_contract_v2', scope: scope);
    expect(cache!.items, [
      {'id': '1', 'value': 'updated'},
      {'id': '2', 'value': 'second'},
    ]);
  });

  test('incremental sync applies equal-timestamp changes and tombstones',
      () async {
    await OfflineConfirmedCache.instance.replace(
      entity: 'customers_incremental_contract_v1',
      scope: scope,
      items: const [
        {'id': '1', 'name': 'old'},
        {'id': '2', 'name': 'remove'},
      ],
      complete: true,
      cursor: '2026-01-01T00:00:00Z|1',
    );
    var cursorSeen = <String?>[];
    final applied = await OfflineIncrementalSync().sync(
      entity: 'customers_incremental_contract_v1',
      scope: scope,
      loadPage: (cursor) async {
        cursorSeen.add(cursor);
        return const OfflineChangePage(
          items: [
            {'id': '1', 'name': 'new'},
            {'id': '3', 'name': 'added'},
          ],
          deletedIds: ['2'],
          nextCursor: '2026-01-01T00:00:00Z|3',
          hasMore: false,
        );
      },
    );
    expect(applied, 3);
    expect(cursorSeen, ['2026-01-01T00:00:00Z|1']);
    final cache = await OfflineConfirmedCache.instance
        .read(entity: 'customers_incremental_contract_v1', scope: scope);
    expect(cache!.cursor, '2026-01-01T00:00:00Z|3');
    expect(cache.items.map((item) => item['id']), ['1', '3']);
  });
}
