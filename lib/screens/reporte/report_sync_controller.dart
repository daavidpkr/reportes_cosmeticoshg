import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/reportes_store.dart';
import '../../services/supabase_reportes_service.dart';
import '../../services/vendedores_store.dart';
import '../../services/diagnostic_logger.dart';

abstract class ReportSyncService {
  Future<List<Map<String, dynamic>>> fetchReports();

  Future<ReportAggregates> fetchAggregates();

  Future<ReportesMensualesResumen> fetchMonthlySummary();

  Future<void> saveMonthlyReport(int year, int month);
}

class SupabaseReportSyncService implements ReportSyncService {
  SupabaseReportSyncService(this._service);

  final SupabaseReportesService _service;

  @override
  Future<List<Map<String, dynamic>>> fetchReports() =>
      _service.obtenerReportesMensuales();

  @override
  Future<ReportAggregates> fetchAggregates() =>
      _service.obtenerAgregadosReportes();

  @override
  Future<ReportesMensualesResumen> fetchMonthlySummary() =>
      _service.obtenerReportesMensualesResumen();

  @override
  Future<void> saveMonthlyReport(int year, int month) =>
      _service.guardarReporteMensual(year, month);
}

abstract class ReportSyncReportsStore {
  List<ReporteMensual> get reports;

  ReporteMensual get active;

  Future<void> load(List<Map<String, dynamic>> data);
}

class ReportesStoreSyncAdapter implements ReportSyncReportsStore {
  ReportesStoreSyncAdapter(this._store);

  final ReportesStore _store;

  @override
  List<ReporteMensual> get reports => _store.reportes;

  @override
  ReporteMensual get active => _store.activo;

  @override
  Future<void> load(List<Map<String, dynamic>> data) =>
      _store.cargarDesdeNube(data);
}

abstract class ReportSyncVendorsStore {
  List<Vendedor> get sellers;

  Future<void> load();
}

class VendedoresSyncAdapter implements ReportSyncVendorsStore {
  VendedoresSyncAdapter(this._store);

  final VendedoresStore _store;

  @override
  List<Vendedor> get sellers => _store.vendedores;

  @override
  Future<void> load() => _store.cargar();
}

class JwtSessionLoadException implements Exception {
  const JwtSessionLoadException();

  @override
  String toString() =>
      'Activa fecha y hora automáticas e inicia sesión nuevamente';
}

class ReportSyncController extends ChangeNotifier {
  ReportSyncController({
    required ReportSyncService service,
    required ReportSyncReportsStore reports,
    required ReportSyncVendorsStore vendors,
    Future<void> Function()? refreshSession,
    Future<bool> Function()? loadCachedReports,
    this.allowOfflineFirst = false,
  })  : _service = service,
        _reports = reports,
        _vendors = vendors,
        _refreshSession = refreshSession ??
            (() => Supabase.instance.client.auth.refreshSession()),
        _loadCachedReports = loadCachedReports;

  final ReportSyncService _service;
  final ReportSyncReportsStore _reports;
  final ReportSyncVendorsStore _vendors;
  final Future<void> Function() _refreshSession;
  final Future<bool> Function()? _loadCachedReports;
  final bool allowOfflineFirst;
  bool _loading = false;
  bool _refreshing = false;
  int _generation = 0;
  ReportAggregates _aggregates = const ReportAggregates.empty();
  ReportesMensualesResumen _monthlySummary =
      const ReportesMensualesResumen.empty();
  Object? _error;
  bool _disposed = false;
  bool _hasConfirmedReports = false;
  Future<bool>? _aggregateRefreshInFlight;

  bool get loading => _loading;
  bool get refreshing => _refreshing;
  List<ReporteMensual> get reports => _reports.reports;
  ReporteMensual get activeReport => _reports.active;
  List<Vendedor> get sellers => _vendors.sellers;
  ReportAggregates get aggregates => _aggregates;
  ReportesMensualesResumen get monthlySummary => _monthlySummary;
  Object? get error => _error;
  bool get hasConfirmedReports => _hasConfirmedReports;

  Future<bool> loadInitial() => _load(initial: true);

  Future<bool> reload() => _load(initial: false);

  Future<bool> refreshAggregates() {
    final inFlight = _aggregateRefreshInFlight;
    if (inFlight != null) return inFlight;
    final future = _refreshAggregates();
    _aggregateRefreshInFlight = future;
    future.whenComplete(() {
      if (identical(_aggregateRefreshInFlight, future)) {
        _aggregateRefreshInFlight = null;
      }
    });
    return future;
  }

  Future<bool> _refreshAggregates() async {
    final generation = ++_generation;
    try {
      final results = await Future.wait<dynamic>([
        _readWithRetry(_service.fetchAggregates),
        _readWithRetry(_service.fetchMonthlySummary),
      ]);
      if (_disposed || generation != _generation) return false;
      _aggregates = results[0] as ReportAggregates;
      _monthlySummary = results[1] as ReportesMensualesResumen;
      _error = null;
      notifyListeners();
      return true;
    } catch (error) {
      await DiagnosticLogger.instance.error(
          'Sincronización', 'No se pudieron actualizar los agregados',
          error: error);
      if (!_disposed && generation == _generation) {
        _error = error;
        notifyListeners();
      }
      return false;
    }
  }

  Future<bool> _load({required bool initial}) async {
    final generation = ++_generation;
    if (initial) {
      _loading = true;
    } else {
      _refreshing = true;
    }
    _error = null;
    notifyListeners();
    try {
      if (initial && allowOfflineFirst && _loadCachedReports != null) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session == null) {
          final loaded = await _loadCachedReports!();
          if (loaded && !_disposed && generation == _generation) {
            _hasConfirmedReports = true;
            notifyListeners();
            return true;
          }
        }
      }
      var jwtRetried = false;
      late List<dynamic> results;
      while (true) {
        try {
          results = await Future.wait<dynamic>([
            _readWithRetry(_service.fetchReports),
            _readWithRetry(_service.fetchAggregates),
            _readWithRetry(_service.fetchMonthlySummary),
            _readWithRetry(_vendors.load),
          ]);
          break;
        } catch (error) {
          if (!_isFutureJwt(error)) rethrow;
          if (jwtRetried) throw const JwtSessionLoadException();
          jwtRetried = true;
          try {
            await _refreshSession();
          } catch (_) {
            throw const JwtSessionLoadException();
          }
        }
      }
      if (_disposed || generation != _generation) return false;
      final reportData = List<Map<String, dynamic>>.from(results[0] as List);
      final aggregates = results[1] as ReportAggregates;
      final monthlySummary = results[2] as ReportesMensualesResumen;
      await _reports.load(reportData);
      if (_disposed || generation != _generation) return false;
      if (reportData.isEmpty) {
        await _service.saveMonthlyReport(
          _reports.active.anio,
          _reports.active.mes,
        );
      }
      if (_disposed || generation != _generation) return false;
      _aggregates = aggregates;
      _monthlySummary = monthlySummary;
      _hasConfirmedReports = reportData.isNotEmpty;
      _error = null;
      notifyListeners();
      return true;
    } catch (error) {
      if (initial && _loadCachedReports != null) {
        try {
          final loaded = await _loadCachedReports!();
          if (loaded && !_disposed && generation == _generation) {
            _hasConfirmedReports = true;
            _error = error;
            notifyListeners();
            return true;
          }
        } catch (_) {
          // The original remote error remains the useful diagnostic.
        }
      }
      await DiagnosticLogger.instance.error(
          'Sincronización', 'No se pudieron cargar los reportes',
          error: error);
      if (!_disposed && generation == _generation) {
        _error = error;
        notifyListeners();
      }
      return false;
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        _refreshing = false;
        notifyListeners();
      }
    }
  }

  bool _isFutureJwt(Object error) {
    if (error is PostgrestException) {
      return error.code == 'PGRST303' ||
          error.message.toLowerCase().contains('jwt issued at future');
    }
    final text = error.toString().toLowerCase();
    return text.contains('pgrst303') || text.contains('jwt issued at future');
  }

  Future<T> _readWithRetry<T>(Future<T> Function() read) async {
    Object? lastError;
    StackTrace? lastStack;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        return await read();
      } catch (error, stackTrace) {
        lastError = error;
        lastStack = stackTrace;
        if (attempt == 2 || !_isTransientReadError(error)) {
          Error.throwWithStackTrace(error, stackTrace);
        }
        await Future<void>.delayed(Duration(milliseconds: 150 * (attempt + 1)));
      }
    }
    Error.throwWithStackTrace(lastError!, lastStack!);
  }

  bool _isTransientReadError(Object error) {
    if (error is TimeoutException) return true;
    final text = error.toString().toLowerCase();
    return text.contains('failed to fetch') ||
        text.contains('network') ||
        text.contains('connection') ||
        text.contains('socket') ||
        text.contains('timeout') ||
        text.contains('503') ||
        text.contains('502') ||
        text.contains('504');
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
