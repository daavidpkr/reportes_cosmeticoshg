import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_store_stub.dart'
    if (dart.library.io) 'offline_store_io.dart'
    if (dart.library.js_interop) 'offline_store_web.dart';
import 'offline_database.dart';

enum OfflineOperationState {
  pending,
  syncing,
  synced,
  pendingAuthentication,
  conflict,
  recoverableError,
  requiresReview,
}

class OfflineOperation {
  const OfflineOperation({
    required this.id,
    required this.userId,
    required this.organizationId,
    required this.entity,
    required this.requestId,
    required this.payload,
    required this.createdAt,
    this.revision,
    this.state = OfflineOperationState.pending,
    this.attempts = 0,
    this.lastError,
    this.fingerprint,
    this.projectId = 'unknown',
    this.schemaVersion = 1,
  });

  final String id, userId, organizationId, entity, requestId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final String? revision, lastError;
  final String? fingerprint;
  final String projectId;
  final int schemaVersion;
  final OfflineOperationState state;
  final int attempts;

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'organization_id': organizationId,
        'entity': entity,
        'request_id': requestId,
        'payload': payload,
        'created_at': createdAt.toIso8601String(),
        'revision': revision,
        'state': state.name,
        'attempts': attempts,
        'last_error': lastError,
        'fingerprint': fingerprint,
        'project_id': projectId,
        'schema_version': schemaVersion,
      };

  factory OfflineOperation.fromJson(Map<String, dynamic> json) =>
      OfflineOperation(
        id: json['id'].toString(),
        userId: json['user_id'].toString(),
        organizationId: json['organization_id'].toString(),
        entity: json['entity'].toString(),
        requestId: json['request_id'].toString(),
        payload: Map<String, dynamic>.from(json['payload'] as Map? ?? const {}),
        createdAt: DateTime.tryParse(json['created_at'].toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        revision: json['revision']?.toString(),
        // Operations written before fingerprints existed are retained but
        // must be reviewed instead of being replayed with uncertain content.
        state: json['fingerprint'] == null
            ? OfflineOperationState.requiresReview
            : OfflineOperationState.values.firstWhere(
                (value) => value.name == json['state'],
                orElse: () => OfflineOperationState.pending,
              ),
        attempts: (json['attempts'] as num?)?.toInt() ?? 0,
        lastError: json['last_error']?.toString(),
        fingerprint: json['fingerprint']?.toString(),
        projectId: json['project_id']?.toString() ?? 'legacy',
        schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      );

  OfflineOperation copyWith(
          {OfflineOperationState? state,
          int? attempts,
          String? lastError,
          String? fingerprint}) =>
      OfflineOperation(
        id: id,
        userId: userId,
        organizationId: organizationId,
        entity: entity,
        requestId: requestId,
        payload: payload,
        createdAt: createdAt,
        revision: revision,
        state: state ?? this.state,
        attempts: attempts ?? this.attempts,
        lastError: lastError ?? this.lastError,
        fingerprint: fingerprint ?? this.fingerprint,
        projectId: projectId,
        schemaVersion: schemaVersion,
      );
}

String offlineOperationFingerprint({
  required String userId,
  required String organizationId,
  required String entity,
  required String requestId,
  required Map<String, dynamic> payload,
}) {
  final canonical = jsonEncode(_canonicalize({
    'user_id': userId,
    'organization_id': organizationId,
    'entity': entity,
    'request_id': requestId,
    'payload': payload,
  }));
  return sha256.convert(utf8.encode(canonical)).toString();
}

Object? _canonicalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return <String, Object?>{
      for (final key in keys) key: _canonicalize(value[key]),
    };
  }
  if (value is Iterable) {
    return value.map(_canonicalize).toList(growable: false);
  }
  return value;
}

class OfflineOutbox {
  OfflineOutbox._();
  static final OfflineOutbox instance = OfflineOutbox._();
  static const _key = 'cosmeticos_hg_offline_outbox_v1';
  static const _databaseKey = 'outbox';
  static const _schemaVersion = 2;
  final _lock = _AsyncLock();
  List<OfflineOperation> _operations = [];
  bool _loaded = false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final stored = await OfflineLocalDatabase.instance.read(_databaseKey);
    var migratedLegacy = false;
    final raw = stored == null ? await readOfflineValue(_key) : null;
    if (stored != null || (raw != null && raw.isNotEmpty)) {
      final decoded = stored ?? jsonDecode(raw!);
      final values = decoded is Map ? decoded['operations'] : decoded;
      migratedLegacy = stored == null;
      _operations = (values as List? ?? const []).whereType<Map>().map((item) {
        final operation =
            OfflineOperation.fromJson(Map<String, dynamic>.from(item));
        final fingerprintMatches = operation.fingerprint == null
            ? false
            : operation.fingerprint ==
                offlineOperationFingerprint(
                  userId: operation.userId,
                  organizationId: operation.organizationId,
                  entity: operation.entity,
                  requestId: operation.requestId,
                  payload: operation.payload,
                );
        // Legacy records without an organization or a valid fingerprint
        // are retained for review and can never be replayed implicitly.
        if (operation.organizationId.isEmpty || !fingerprintMatches) {
          return operation.copyWith(
            state: OfflineOperationState.requiresReview,
            lastError: 'Operación heredada con ámbito incompleto.',
          );
        }
        return operation;
      }).toList();
    }
    _loaded = true;
    if (migratedLegacy) {
      await _persist();
      // The legacy copy is removed only after the database transaction has
      // succeeded, so a failed migration remains recoverable.
      await deleteOfflineValue(_key);
    }
  }

  Future<List<OfflineOperation>> all() => _lock.run(() async {
        await _ensureLoaded();
        return List.unmodifiable(_operations);
      });

  Future<void> enqueue(OfflineOperation operation) => _lock.run(() async {
        await _ensureLoaded();
        final fingerprint = operation.fingerprint ??
            offlineOperationFingerprint(
                userId: operation.userId,
                organizationId: operation.organizationId,
                entity: operation.entity,
                requestId: operation.requestId,
                payload: operation.payload);
        if (_operations.any((item) => item.requestId == operation.requestId)) {
          final existing = _operations
              .firstWhere((item) => item.requestId == operation.requestId);
          if (existing.fingerprint == null) {
            throw StateError('offline request id requires manual review');
          }
          if (existing.fingerprint != fingerprint) {
            throw StateError(
                'offline request id reused with different content');
          }
          return;
        }
        _operations.add(operation.copyWith(fingerprint: fingerprint));
        await _persist();
      });

  Future<void> update(OfflineOperation operation) => _lock.run(() async {
        await _ensureLoaded();
        final index = _operations.indexWhere((item) => item.id == operation.id);
        if (index == -1) return;
        _operations[index] = operation;
        await _persist();
      });

  Future<void> remove(String id) => _lock.run(() async {
        await _ensureLoaded();
        _operations.removeWhere((item) => item.id == id);
        await _persist();
      });

  Future<void> clearForUser(String userId) => _lock.run(() async {
        await _ensureLoaded();
        _operations.removeWhere((item) => item.userId == userId);
        await _persist();
      });

  Future<void> _persist() => OfflineLocalDatabase.instance.write(
        _databaseKey,
        {
          'schema_version': _schemaVersion,
          'operations': _operations.map((item) => item.toJson()).toList(),
        },
      );
}

class OfflineSyncEngine {
  OfflineSyncEngine({required this.replay, this.allowedEntities = const {}});
  final Future<void> Function(OfflineOperation operation) replay;
  final Set<String> allowedEntities;
  bool _running = false;
  static bool _globalRunning = false;

  Future<void> sync() async {
    if (_running || _globalRunning) return;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return;
    final organizationId =
        session.user.userMetadata?['organization_id']?.toString() ??
            session.user.appMetadata['organization_id']?.toString() ??
            '';
    if (organizationId.isEmpty) return;
    _running = true;
    _globalRunning = true;
    try {
      final operations = await OfflineOutbox.instance.all();
      for (final operation in operations.where((item) =>
          item.userId == session.user.id &&
          item.organizationId == organizationId &&
          (item.state == OfflineOperationState.pending ||
              item.state == OfflineOperationState.syncing ||
              item.state == OfflineOperationState.recoverableError) &&
          item.fingerprint != null)) {
        if (allowedEntities.isNotEmpty &&
            !allowedEntities.contains(operation.entity)) {
          await OfflineOutbox.instance.update(operation.copyWith(
            state: OfflineOperationState.requiresReview,
            lastError: 'Tipo de operación no registrado: ${operation.entity}',
          ));
          continue;
        }
        final syncing = operation.copyWith(
          state: OfflineOperationState.syncing,
          attempts: operation.attempts + 1,
        );
        await OfflineOutbox.instance.update(syncing);
        try {
          await replay(syncing);
          await OfflineOutbox.instance.remove(syncing.id);
        } on Object catch (error) {
          final message = error.toString().toLowerCase();
          final state = message.contains('jwt') ||
                  message.contains('session') ||
                  message.contains('unauthorized')
              ? OfflineOperationState.pendingAuthentication
              : message.contains('conflict')
                  ? OfflineOperationState.conflict
                  : message.contains('invalid') ||
                          message.contains('permission')
                      ? OfflineOperationState.requiresReview
                      : OfflineOperationState.recoverableError;
          await OfflineOutbox.instance.update(syncing.copyWith(
            state: state,
            lastError: error.toString(),
          ));
          break;
        }
      }
    } finally {
      _running = false;
      _globalRunning = false;
    }
  }
}

class _AsyncLock {
  Future<void> _tail = Future.value();
  Future<T> run<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_, __) {});
    return result;
  }
}
