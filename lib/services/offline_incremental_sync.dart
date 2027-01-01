import 'offline_confirmed_cache.dart';
import 'offline_database.dart';

class OfflineChangePage {
  const OfflineChangePage({
    required this.items,
    required this.deletedIds,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> items;
  final List<String> deletedIds;
  final String? nextCursor;
  final bool hasMore;
}

typedef OfflineChangeLoader = Future<OfflineChangePage> Function(
    String? cursor);

/// Applies ordered change pages to a confirmed projection. The cursor is
/// stored only after the projection write succeeds. A server cursor should
/// encode `(updated_at, stable_id)` to handle equal timestamps safely.
class OfflineIncrementalSync {
  OfflineIncrementalSync({OfflineConfirmedCache? cache})
      : _cache = cache ?? OfflineConfirmedCache.instance;

  final OfflineConfirmedCache _cache;

  Future<int> sync({
    required String entity,
    required OfflineCacheScope scope,
    required OfflineChangeLoader loadPage,
    String idField = 'id',
  }) async {
    if (!scope.isValid) {
      throw ArgumentError('El ámbito de sincronización es inválido.');
    }
    final current = await _cache.read(entity: entity, scope: scope);
    var cursor = current?.cursor;
    var items =
        current?.items.toList(growable: true) ?? <Map<String, dynamic>>[];
    var applied = 0;
    while (true) {
      final page = await loadPage(cursor);
      final byId = <String, Map<String, dynamic>>{
        for (final item in items)
          if (item[idField]?.toString().isNotEmpty == true)
            item[idField].toString(): item,
      };
      for (final id in page.deletedIds) {
        byId.remove(id);
        applied++;
      }
      for (final item in page.items) {
        final id = item[idField]?.toString();
        if (id == null || id.isEmpty) continue;
        byId[id] = item;
        applied++;
      }
      items = byId.values.toList(growable: false);
      await _cache.replace(
        entity: entity,
        scope: scope,
        items: items,
        complete: current?.complete ?? true,
        cursor: page.nextCursor,
      );
      cursor = page.nextCursor;
      await OfflineLocalDatabase.instance.write(
        'offline-sync:${scope.fingerprint}:$entity',
        {
          'cursor': cursor,
          'updated_at': DateTime.now().toUtc().toIso8601String()
        },
      );
      if (!page.hasMore) return applied;
    }
  }
}
