import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:cosmeticos_hg_reportes/screens/reporte/report_sync_controller.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/reportes_store.dart';
import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';

class _Service implements ReportSyncService {
  _Service({this.failForever = false});
  final bool failForever;
  int calls = 0;

  Object _jwt() => const PostgrestException(
        message: 'JWT issued at future',
        code: 'PGRST303',
        details: '',
        hint: '',
      );

  @override
  Future<List<Map<String, dynamic>>> fetchReports() async {
    calls++;
    if (calls == 1 || failForever) throw _jwt();
    return [
      {'anio': 2026, 'mes': 1},
    ];
  }

  @override
  Future<ReportAggregates> fetchAggregates() async {
    if (failForever) throw _jwt();
    return const ReportAggregates.empty();
  }

  @override
  Future<ReportesMensualesResumen> fetchMonthlySummary() async {
    if (failForever) throw _jwt();
    return const ReportesMensualesResumen.empty();
  }

  @override
  Future<void> saveMonthlyReport(int year, int month) async {}
}

class _Reports implements ReportSyncReportsStore {
  @override
  final reports = <ReporteMensual>[];
  @override
  late ReporteMensual active;

  @override
  Future<void> load(List<Map<String, dynamic>> data) async {
    reports
      ..clear()
      ..addAll(data.map((row) => ReporteMensual(
            anio: row['anio'] as int,
            mes: row['mes'] as int,
          )));
    active = reports.first;
  }
}

class _Vendors implements ReportSyncVendorsStore {
  @override
  final sellers = <Vendedor>[];
  @override
  Future<void> load() async {}
}

void main() {
  test('JWT future refreshes once and retries the complete load once',
      () async {
    final service = _Service();
    final reports = _Reports();
    var refreshes = 0;
    final controller = ReportSyncController(
      service: service,
      reports: reports,
      vendors: _Vendors(),
      refreshSession: () async => refreshes++,
    );

    expect(await controller.loadInitial(), isTrue);
    expect(refreshes, 1);
    expect(service.calls, 2);
    expect(reports.active.id, '2026-01');
    controller.dispose();
  });

  test('JWT future gives the clock message after one retry', () async {
    final service = _Service(failForever: true);
    final controller = ReportSyncController(
      service: service,
      reports: _Reports(),
      vendors: _Vendors(),
      refreshSession: () async {},
    );

    expect(await controller.loadInitial(), isFalse);
    expect(controller.error, isA<JwtSessionLoadException>());
    expect(controller.error.toString(),
        'Activa fecha y hora automáticas e inicia sesión nuevamente');
    expect(service.calls, 2);
    controller.dispose();
  });
}
