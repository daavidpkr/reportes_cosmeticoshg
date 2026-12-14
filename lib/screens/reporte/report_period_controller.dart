import 'package:flutter/foundation.dart';

import '../../models/fila_venta.dart';
import '../../services/reportes_store.dart';
import '../../services/supabase_reportes_service.dart';

abstract interface class ReportPeriodStore {
  List<ReporteMensual> get reports;
  ReporteMensual get active;
  Future<void> restore();
  bool create(int year, int month);
  void activate(ReporteMensual report);
  ReporteMensual removeActive();
  Future<void> persistActive();
}

class ReportesStorePeriodAdapter implements ReportPeriodStore {
  ReportesStorePeriodAdapter(this.store);

  final ReportesStore store;

  @override
  List<ReporteMensual> get reports => store.reportes;

  @override
  ReporteMensual get active => store.activo;

  @override
  Future<void> restore() async {}

  @override
  bool create(int year, int month) => store.crear(year, month);

  @override
  void activate(ReporteMensual report) => store.activo = report;

  @override
  ReporteMensual removeActive() => store.eliminarActivo();

  @override
  Future<void> persistActive() => store.guardar();
}

abstract interface class ReportPeriodService {
  Future<void> createReport(int year, int month);
  Future<void> deleteReport(int year, int month);
  Future<void> deleteRows(String reportName);
}

class SupabaseReportPeriodService implements ReportPeriodService {
  SupabaseReportPeriodService(this.service);

  final SupabaseReportesService service;

  @override
  Future<void> createReport(int year, int month) =>
      service.guardarReporteMensual(year, month);

  @override
  Future<void> deleteReport(int year, int month) =>
      service.eliminarReporteMensual(year, month);

  @override
  Future<void> deleteRows(String reportName) =>
      service.eliminarFilasReporte(reportName);
}

class ReportPeriodController extends ChangeNotifier {
  ReportPeriodController({
    required this.store,
    required this.service,
    this.onActiveChanged,
  });

  final ReportPeriodStore store;
  final ReportPeriodService service;
  final void Function(ReporteMensual report)? onActiveChanged;

  List<ReporteMensual> get reports => List.unmodifiable(store.reports);
  ReporteMensual get active => store.active;

  Future<void> restore() => store.restore();

  Future<void> persistActive() => store.persistActive();

  Future<bool> activate(ReporteMensual report, {bool persist = true}) async {
    if (!store.reports.contains(report)) return false;
    store.activate(report);
    if (persist) await store.persistActive();
    onActiveChanged?.call(report);
    notifyListeners();
    return true;
  }

  Future<bool> create(int year, int month) async {
    if (store.reports.any((item) => item.anio == year && item.mes == month)) {
      return false;
    }
    await service.createReport(year, month);
    if (!store.create(year, month)) return false;
    await store.persistActive();
    onActiveChanged?.call(active);
    notifyListeners();
    return true;
  }

  Future<bool> deleteActive() async {
    if (store.reports.length <= 1) return false;
    final report = active;
    await service.deleteRows(report.nombre);
    await service.deleteReport(report.anio, report.mes);
    store.removeActive();
    await store.persistActive();
    onActiveChanged?.call(active);
    notifyListeners();
    return true;
  }
}

// Keeps the controller contract independent from the row model's mutable UI.
FilaVenta copyReportRow(FilaVenta row) => FilaVenta.fromJson(row.toJson());
