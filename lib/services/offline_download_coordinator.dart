import 'offline_confirmed_cache.dart';
import 'offline_database.dart';

typedef OfflinePageLoader = Future<OfflineDownloadPage> Function(
    String? cursor, int limit);

class OfflineDownloadPage {
  const OfflineDownloadPage({
    required this.items,
    this.nextCursor,
    this.hasMore = false,
  });

  final List<Map<String, dynamic>> items;
  final String? nextCursor;
  final bool hasMore;
}

class OfflineDownloadProgress {
  const OfflineDownloadProgress({
    required this.entity,
    required this.downloaded,
    required this.complete,
    this.error,
  });

  final String entity;
  final int downloaded;
  final bool complete;
  final Object? error;
}

/// Resumable, scoped full download. Each page is committed to the confirmed
/// projection before its cursor advances, so an interruption never discards
/// already recovered pages.
class OfflineDownloadCoordinator {
  OfflineDownloadCoordinator({OfflineConfirmedCache? cache})
      : _cache = cache ?? OfflineConfirmedCache.instance;

  final OfflineConfirmedCache _cache;

  String _checkpointKey(OfflineCacheScope scope, String entity) =>
      'offline-download:${scope.fingerprint}:$entity';

  Future<OfflineDownloadProgress> download({
    required String entity,
    required OfflineCacheScope scope,
    required OfflinePageLoader loadPage,
    int pageSize = 100,
    void Function(OfflineDownloadProgress progress)? onProgress,
  }) async {
    if (!scope.isValid) {
      throw ArgumentError('El ámbito de descarga es inválido.');
    }
    if (pageSize <= 0) throw ArgumentError.value(pageSize, 'pageSize');
    final key = _checkpointKey(scope, entity);
    final checkpoint = await OfflineLocalDatabase.instance.read(key);
    var cursor = checkpoint?['cursor']?.toString();
    var items = <Map<String, dynamic>>[
      ...(checkpoint?['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item)),
    ];
    var complete = checkpoint?['complete'] == true;
    if (complete) {
      return OfflineDownloadProgress(
          entity: entity, downloaded: items.length, complete: true);
    }
    try {
      while (true) {
        final page = await loadPage(cursor, pageSize);
        final byKey = <String, Map<String, dynamic>>{
          for (final item in items) _stableKey(item): item,
        };
        for (final item in page.items) {
          byKey[_stableKey(item)] = item;
        }
        items = byKey.values.toList(growable: false);
        complete = !page.hasMore;
        await _cache.replace(
          entity: entity,
          scope: scope,
          items: items,
          complete: complete,
          cursor: page.nextCursor,
        );
        cursor = page.nextCursor;
        await OfflineLocalDatabase.instance.write(key, {
          'schema_version': 1,
          'entity': entity,
          'cursor': cursor,
          'items': items,
          'complete': complete,
        });
        final progress = OfflineDownloadProgress(
            entity: entity, downloaded: items.length, complete: complete);
        onProgress?.call(progress);
        if (complete) return progress;
      }
    } catch (error) {
      final progress = OfflineDownloadProgress(
        entity: entity,
        downloaded: items.length,
        complete: false,
        error: error,
      );
      onProgress?.call(progress);
      return progress;
    }
  }

  String _stableKey(Map<String, dynamic> item) {
    for (final field in const [
      'id',
      'uuid',
      'ref_fact',
      'factura_id',
      'code'
    ]) {
      final value = item[field]?.toString();
      if (value != null && value.isNotEmpty) return '$field:$value';
    }
    return item.entries.map((entry) => '${entry.key}=${entry.value}').join('|');
  }
}
