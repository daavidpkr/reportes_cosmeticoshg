import 'offline_confirmed_cache.dart';
import 'offline_database.dart';

class OfflinePreparationTask {
  const OfflinePreparationTask({required this.id, required this.run});

  final String id;
  final Future<int> Function() run;
}

class OfflinePreparationTaskState {
  const OfflinePreparationTaskState({
    required this.id,
    required this.status,
    required this.count,
    this.error,
  });

  final String id;
  final String status;
  final int count;
  final String? error;

  bool get complete => status == 'complete';

  Map<String, dynamic> toJson() => {
        'id': id,
        'status': status,
        'count': count,
        'error': error,
      };

  factory OfflinePreparationTaskState.fromJson(Map<String, dynamic> json) =>
      OfflinePreparationTaskState(
        id: json['id']?.toString() ?? '',
        status: json['status']?.toString() ?? 'pending',
        count: (json['count'] as num?)?.toInt() ?? 0,
        error: json['error']?.toString(),
      );
}

class OfflinePreparationSnapshot {
  const OfflinePreparationSnapshot({
    required this.scope,
    required this.tasks,
    required this.running,
    required this.prepared,
    this.lastError,
    this.lastSuccessfulAt,
  });

  final OfflineCacheScope scope;
  final List<OfflinePreparationTaskState> tasks;
  final bool running;
  final bool prepared;
  final String? lastError;
  final DateTime? lastSuccessfulAt;

  int get completedCount => tasks.where((task) => task.complete).length;
  int get totalCount => tasks.length;
  double get progress => totalCount == 0 ? 0 : completedCount / totalCount;
}

/// Coordinates real repository adapters while keeping resumable state in the
/// same Sembast/IndexedDB database as confirmed projections.
class OfflinePreparationCoordinator {
  OfflinePreparationCoordinator({
    required this.scope,
    required List<OfflinePreparationTask> tasks,
  }) : tasks = List.unmodifiable(tasks);

  final OfflineCacheScope scope;
  final List<OfflinePreparationTask> tasks;

  String get _key => 'offline-preparation:${scope.fingerprint}';

  Future<OfflinePreparationSnapshot> snapshot() async {
    final stored = await OfflineLocalDatabase.instance.read(_key);
    final states = (stored?['tasks'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => OfflinePreparationTaskState.fromJson(
            Map<String, dynamic>.from(item)))
        .toList(growable: true);
    final byId = {for (final state in states) state.id: state};
    final normalized = tasks
        .map((task) =>
            byId[task.id] ??
            OfflinePreparationTaskState(
                id: task.id, status: 'pending', count: 0))
        .toList(growable: false);
    final lastSuccessfulAt =
        DateTime.tryParse(stored?['last_successful_at']?.toString() ?? '');
    return OfflinePreparationSnapshot(
      scope: scope,
      tasks: normalized,
      running: stored?['running'] == true,
      prepared: stored?['prepared'] == true &&
          normalized.isNotEmpty &&
          normalized.every((task) => task.complete),
      lastError: stored?['last_error']?.toString(),
      lastSuccessfulAt: lastSuccessfulAt,
    );
  }

  Future<OfflinePreparationSnapshot> prepare({
    bool resume = true,
    void Function(OfflinePreparationSnapshot snapshot)? onProgress,
  }) async {
    if (!scope.isValid) {
      throw ArgumentError('El ámbito de preparación offline es inválido.');
    }
    var current = await snapshot();
    final states = <String, OfflinePreparationTaskState>{
      for (final state in current.tasks) state.id: state,
    };
    await _persist(states.values, running: true, prepared: false);
    try {
      for (final task in tasks) {
        final previous = states[task.id];
        if (resume && previous?.complete == true) continue;
        states[task.id] = OfflinePreparationTaskState(
            id: task.id, status: 'running', count: previous?.count ?? 0);
        current = await snapshot();
        onProgress?.call(current);
        await _persist(states.values, running: true, prepared: false);
        try {
          final count = await task.run();
          states[task.id] = OfflinePreparationTaskState(
              id: task.id, status: 'complete', count: count);
          await _persist(states.values, running: true, prepared: false);
          current = await snapshot();
          onProgress?.call(current);
        } catch (error) {
          states[task.id] = OfflinePreparationTaskState(
            id: task.id,
            status: 'error',
            count: previous?.count ?? 0,
            error: error.toString(),
          );
          await _persist(states.values,
              running: false, prepared: false, lastError: error.toString());
          current = await snapshot();
          onProgress?.call(current);
          return current;
        }
      }
      await _persist(
        states.values,
        running: false,
        prepared: states.length == tasks.length &&
            states.values.every((state) => state.complete),
        lastSuccessfulAt: DateTime.now().toUtc(),
        lastError: null,
      );
      current = await snapshot();
      onProgress?.call(current);
      return current;
    } catch (error) {
      await _persist(states.values,
          running: false, prepared: false, lastError: error.toString());
      return snapshot();
    }
  }

  Future<void> retryRecoverable() async {
    final current = await snapshot();
    final states = <String, OfflinePreparationTaskState>{
      for (final state in current.tasks)
        state.id: state.status == 'error'
            ? OfflinePreparationTaskState(
                id: state.id, status: 'pending', count: state.count)
            : state,
    };
    await _persist(states.values,
        running: false, prepared: false, lastError: null);
  }

  Future<void> _persist(
    Iterable<OfflinePreparationTaskState> states, {
    required bool running,
    required bool prepared,
    String? lastError,
    DateTime? lastSuccessfulAt,
  }) async {
    await OfflineLocalDatabase.instance.write(_key, {
      'schema_version': 1,
      'scope': scope.fingerprint,
      'running': running,
      'prepared': prepared,
      'last_error': lastError,
      'last_successful_at': lastSuccessfulAt?.toIso8601String(),
      'tasks': states.map((state) => state.toJson()).toList(growable: false),
    });
  }
}
