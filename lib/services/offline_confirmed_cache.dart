import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'offline_database.dart';

/// Scope of a local projection. A cache record can never be read without the
/// same project, user and organization that created it.
class OfflineCacheScope {
  const OfflineCacheScope({
    required this.projectId,
    required this.userId,
    required this.organizationId,
  });

  final String projectId;
  final String userId;
  final String organizationId;

  bool get isValid =>
      projectId.trim().isNotEmpty &&
      userId.trim().isNotEmpty &&
      organizationId.trim().isNotEmpty;

  String get fingerprint => sha256
      .convert(utf8.encode('$projectId\u0000$userId\u0000$organizationId'))
      .toString();
}

class OfflineCachedCollection {
  const OfflineCachedCollection({
    required this.entity,
    required this.scope,
    required this.items,
    required this.complete,
    required this.updatedAt,
    this.cursor,
  });

  final String entity;
  final OfflineCacheScope scope;
  final List<Map<String, dynamic>> items;
  final bool complete;
  final DateTime updatedAt;
  final String? cursor;
}

/// Durable confirmed-data projections shared by report, customer and catalog
/// repositories. Pending mutations remain in OfflineOutbox and are never
/// merged into this confirmed collection implicitly.
class OfflineConfirmedCache {
  OfflineConfirmedCache._();
  static final instance = OfflineConfirmedCache._();

  String _key(String entity, OfflineCacheScope scope) =>
      'confirmed:$entity:${scope.fingerprint}';

  Future<void> replace({
    required String entity,
    required OfflineCacheScope scope,
    required Iterable<Map<String, dynamic>> items,
    required bool complete,
    String? cursor,
    DateTime? updatedAt,
  }) async {
    if (!scope.isValid) {
      throw ArgumentError('El ámbito de caché está incompleto.');
    }
    await OfflineLocalDatabase.instance.write(_key(entity, scope), {
      'schema_version': 1,
      'entity': entity,
      'project_id': scope.projectId,
      'user_id': scope.userId,
      'organization_id': scope.organizationId,
      'complete': complete,
      'cursor': cursor,
      'updated_at': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'items': items.toList(growable: false),
    });
  }

  Future<OfflineCachedCollection?> read({
    required String entity,
    required OfflineCacheScope scope,
  }) async {
    if (!scope.isValid) return null;
    final value = await OfflineLocalDatabase.instance.read(_key(entity, scope));
    if (value == null ||
        value['entity']?.toString() != entity ||
        value['project_id']?.toString() != scope.projectId ||
        value['user_id']?.toString() != scope.userId ||
        value['organization_id']?.toString() != scope.organizationId) {
      return null;
    }
    final updatedAt = DateTime.tryParse(value['updated_at']?.toString() ?? '');
    final rawItems = value['items'];
    if (updatedAt == null || rawItems is! List) return null;
    return OfflineCachedCollection(
      entity: entity,
      scope: scope,
      items: rawItems
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false),
      complete: value['complete'] == true,
      updatedAt: updatedAt,
      cursor: value['cursor']?.toString(),
    );
  }

  Future<void> clear({
    required String entity,
    required OfflineCacheScope scope,
  }) =>
      OfflineLocalDatabase.instance.delete(_key(entity, scope));
}
