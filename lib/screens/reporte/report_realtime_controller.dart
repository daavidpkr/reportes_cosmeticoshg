import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/supabase_reportes_service.dart';
import '../../services/diagnostic_logger.dart';

abstract class ReportRealtimeService {
  Future<List<Map<String, dynamic>>> fetchRows(String reportName);

  Stream<List<Map<String, dynamic>>> observeRows(String reportName);
}

class SupabaseReportRealtimeService implements ReportRealtimeService {
  SupabaseReportRealtimeService(this._service);

  final SupabaseReportesService _service;

  @override
  Future<List<Map<String, dynamic>>> fetchRows(String reportName) =>
      _service.obtenerFilasReporte(reportName);

  @override
  Stream<List<Map<String, dynamic>>> observeRows(String reportName) =>
      _service.observarFilas(reportName);
}

class ReportRealtimeTarget {
  const ReportRealtimeTarget({required this.id, required this.name});

  final String id;
  final String name;
}

class ReportRealtimeController extends ChangeNotifier {
  ReportRealtimeController({
    required ReportRealtimeService service,
    this.onRows,
    this.onError,
  }) : _service = service;

  final ReportRealtimeService _service;
  final void Function(List<Map<String, dynamic>> rows)? onRows;
  final void Function(Object error)? onError;
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  ReportRealtimeTarget? _target;
  List<Map<String, dynamic>>? _lastRows;
  Object? _error;
  int _generation = 0;
  bool _foreground = true;
  bool _disposed = false;

  bool get connected => _subscription != null;
  bool get foreground => _foreground;
  ReportRealtimeTarget? get target => _target;
  List<Map<String, dynamic>>? get lastRows => _lastRows;
  Object? get error => _error;
  int get generation => _generation;

  Future<void> listen(ReportRealtimeTarget target) async {
    _target = target;
    final generation = ++_generation;
    await _cancelSubscription();
    if (!_valid(generation, target)) return;
    _subscription = _service.observeRows(target.name).listen(
          (rows) => _acceptRows(generation, target, rows),
          onError: (Object error) => _acceptError(generation, target, error),
        );
    notifyListeners();
  }

  Future<void> reconnect(ReportRealtimeTarget target) async {
    if (_target?.id != target.id) _lastRows = null;
    _target = target;
    final generation = ++_generation;
    await _cancelSubscription();
    if (!_valid(generation, target)) return;
    try {
      final rows = await _service.fetchRows(target.name);
      if (!_valid(generation, target)) return;
      _acceptRows(generation, target, rows);
      await listen(target);
    } catch (error) {
      await DiagnosticLogger.instance
          .error('Realtime', 'No se pudo reconectar el reporte', error: error);
      if (_valid(generation, target)) _acceptError(generation, target, error);
    }
  }

  Future<void> pause() async {
    _foreground = false;
    _generation++;
    await _cancelSubscription();
    if (!_disposed) notifyListeners();
  }

  Future<void> resume(ReportRealtimeTarget target) async {
    _foreground = true;
    await reconnect(target);
  }

  Future<void> cancel() async {
    _generation++;
    await _cancelSubscription();
    if (!_disposed) notifyListeners();
  }

  bool _valid(int generation, ReportRealtimeTarget target) =>
      !_disposed &&
      _foreground &&
      generation == _generation &&
      _target?.id == target.id;

  void _acceptRows(
    int generation,
    ReportRealtimeTarget target,
    List<Map<String, dynamic>> rows,
  ) {
    if (!_valid(generation, target)) return;
    _lastRows = List<Map<String, dynamic>>.from(rows);
    _error = null;
    onRows?.call(_lastRows!);
    notifyListeners();
  }

  void _acceptError(
    int generation,
    ReportRealtimeTarget target,
    Object error,
  ) {
    if (!_valid(generation, target)) return;
    if (error.toString().contains('1000')) return;
    unawaited(DiagnosticLogger.instance
        .error('Realtime', 'Conexión Realtime interrumpida', error: error));
    _error = error;
    onError?.call(error);
    notifyListeners();
  }

  Future<void> _cancelSubscription() async {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) await subscription.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    final subscription = _subscription;
    _subscription = null;
    unawaited(subscription?.cancel());
    super.dispose();
  }
}
