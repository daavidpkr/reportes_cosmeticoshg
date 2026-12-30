import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_store_stub.dart'
    if (dart.library.io) 'offline_store_io.dart'
    if (dart.library.js_interop) 'offline_store_web.dart';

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
  });

  final String id, userId, organizationId, entity, requestId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final String? revision, lastError;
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
      };

  factory OfflineOperation.fromJson(Map<String, dynamic> json) =>
      OfflineOperation(
        id: json['id'].toString(),
        userId: json['user_id'].toString(),
        organizationId: json['organization_id'].toString(),
        entity: json['entity'].toString(),
        requestId: json['request_id'].toString(),
        payload: Map<String, dynamic>.from(json['payload'] as Map? ?? const {}),
        createdAt:
            DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
        revision: json['revision']?.toString(),
        state: OfflineOperationState.values.firstWhere(
          (value) => value.name == json['state'],
          orElse: () => OfflineOperationState.pending,
        ),
        attempts: (json['attempts'] as num?)?.toInt() ?? 0,
        lastError: json['last_error']?.toString(),
      );

  OfflineOperation copyWith(
          {OfflineOperationState? state, int? attempts, String? lastError}) =>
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
      );
}

class OfflineOutbox {
  OfflineOutbox._();
  static final OfflineOutbox instance = OfflineOutbox._();
  static const _key = 'cosmeticos_hg_offline_outbox_v1';
  final _lock = _AsyncLock();
  List<OfflineOperation> _operations = [];
  bool _loaded = false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final raw = await readOfflineValue(_key);
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw) as List? ?? const [];
      _operations = decoded
          .whereType<Map>()
          .map((item) =>
              OfflineOperation.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    }
    _loaded = true;
  }

  Future<List<OfflineOperation>> all() => _lock.run(() async {
        await _ensureLoaded();
        return List.unmodifiable(_operations);
      });

  Future<void> enqueue(OfflineOperation operation) => _lock.run(() async {
        await _ensureLoaded();
        if (_operations.any((item) => item.requestId == operation.requestId)) {
          return;
        }
        _operations.add(operation);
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

  Future<void> _persist() => writeOfflineValue(
        _key,
        jsonEncode(_operations.map((item) => item.toJson()).toList()),
      );
}

class OfflineSyncEngine {
  OfflineSyncEngine({required this.replay});
  final Future<void> Function(OfflineOperation operation) replay;
  bool _running = false;

  Future<void> sync() async {
    if (_running) return;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return;
    _running = true;
    try {
      final operations = await OfflineOutbox.instance.all();
      for (final operation in operations.where((item) =>
          item.userId == session.user.id &&
          item.state == OfflineOperationState.pending)) {
        final syncing = operation.copyWith(
          state: OfflineOperationState.syncing,
          attempts: operation.attempts + 1,
        );
        await OfflineOutbox.instance.update(syncing);
        try {
          await replay(syncing);
          await OfflineOutbox.instance.remove(syncing.id);
        } on Object catch (error) {
          await OfflineOutbox.instance.update(syncing.copyWith(
            state: OfflineOperationState.recoverableError,
            lastError: error.toString(),
          ));
          break;
        }
      }
    } finally {
      _running = false;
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
