import 'dart:async';

import 'package:cosmeticos_hg_reportes/screens/reporte/report_realtime_controller.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_sync_controller.dart';
import 'package:cosmeticos_hg_reportes/services/reportes_store.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSyncService implements ReportSyncService {
  List<Map<String, dynamic>> reportsData = const [];
  ReportAggregates aggregates = const ReportAggregates.empty();
  ReportesMensualesResumen monthlySummary =
      const ReportesMensualesResumen.empty();
  final List<Completer<List<Map<String, dynamic>>>> reportRequests = [];
  int aggregateRequests = 0;
  int savedReports = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchReports() {
    final request = Completer<List<Map<String, dynamic>>>();
    reportRequests.add(request);
    return request.future;
  }

  @override
  Future<ReportAggregates> fetchAggregates() async {
    aggregateRequests++;
    return aggregates;
  }

  @override
  Future<ReportesMensualesResumen> fetchMonthlySummary() async =>
      monthlySummary;

  @override
  Future<void> saveMonthlyReport(int year, int month) async {
    savedReports++;
  }
}

class FakeReportsStore implements ReportSyncReportsStore {
  @override
  final List<ReporteMensual> reports = [];

  @override
  late ReporteMensual active;

  @override
  Future<void> load(List<Map<String, dynamic>> data) async {
    reports
      ..clear()
      ..addAll(
        data.map(
          (item) => ReporteMensual(
            anio: item['anio'] as int,
            mes: item['mes'] as int,
          ),
        ),
      );
    if (reports.isEmpty) reports.add(ReporteMensual(anio: 2026, mes: 1));
    active = reports.last;
  }
}

class FakeVendorsStore implements ReportSyncVendorsStore {
  @override
  final sellers = <Vendedor>[];
  int loads = 0;

  @override
  Future<void> load() async {
    loads++;
    sellers.add(const Vendedor(codigo: 'A', nombre: 'Ana'));
  }
}

class FakeRealtimeService implements ReportRealtimeService {
  final Map<String, StreamController<List<Map<String, dynamic>>>> channels = {};
  final Map<String, int> observeCounts = {};
  final Map<String, int> cancelCounts = {};
  final Map<String, Completer<List<Map<String, dynamic>>>> fetches = {};

  @override
  Future<List<Map<String, dynamic>>> fetchRows(String reportName) =>
      (fetches[reportName] ??= Completer<List<Map<String, dynamic>>>()).future;

  @override
  Stream<List<Map<String, dynamic>>> observeRows(String reportName) {
    final source = StreamController<List<Map<String, dynamic>>>.broadcast(
      onCancel: () {
        cancelCounts[reportName] = (cancelCounts[reportName] ?? 0) + 1;
      },
    );
    channels[reportName] = source;
    observeCounts[reportName] = (observeCounts[reportName] ?? 0) + 1;
    return source.stream;
  }
}

ReportSyncController makeSyncController(FakeSyncService service) =>
    ReportSyncController(
      service: service,
      reports: FakeReportsStore(),
      vendors: FakeVendorsStore(),
    );

void main() {
  group('ReportSyncController', () {
    test('carga inicial y recarga exponen datos, vendedores y agregados',
        () async {
      final service = FakeSyncService();
      service.monthlySummary = const ReportesMensualesResumen(
        totalVentas: 100,
        totalPorCobrar: 40,
        meses: [
          VentaMensual(
            anio: 2026,
            mes: 1,
            valorVentas: 100,
            valorPorCobrar: 40,
          ),
        ],
        facturasImplicadas: 1,
      );
      final controller = makeSyncController(service);
      addTearDown(controller.dispose);

      final initial = controller.loadInitial();
      expect(controller.loading, isTrue);
      service.reportRequests.single.complete([
        {'anio': 2026, 'mes': 1},
      ]);
      expect(await initial, isTrue);
      expect(controller.reports.single.id, '2026-01');
      expect(controller.sellers.single.nombre, 'Ana');
      expect(controller.monthlySummary.paraPeriodo(2026, 1)?.valorVentas, 100);
      expect(controller.loading, isFalse);

      service.reportsData = [
        {'anio': 2026, 'mes': 2},
      ];
      final reload = controller.reload();
      expect(controller.refreshing, isTrue);
      service.reportRequests.last.complete([
        {'anio': 2026, 'mes': 2},
      ]);
      expect(await reload, isTrue);
      expect(controller.activeReport.id, '2026-02');
      expect(controller.refreshing, isFalse);
    });

    test('descarta la respuesta tardía de una solicitud anterior', () async {
      final service = FakeSyncService();
      final controller = makeSyncController(service);
      addTearDown(controller.dispose);

      final first = controller.loadInitial();
      final second = controller.reload();
      service.reportRequests[1].complete([
        {'anio': 2026, 'mes': 2},
      ]);
      expect(await second, isTrue);
      service.reportRequests[0].complete([
        {'anio': 2026, 'mes': 1},
      ]);
      expect(await first, isFalse);
      expect(controller.activeReport.id, '2026-02');
    });

    test('conserva datos válidos cuando falla una recarga', () async {
      final service = FakeSyncService();
      final controller = makeSyncController(service);
      addTearDown(controller.dispose);

      final initial = controller.loadInitial();
      service.reportRequests.single.complete([
        {'anio': 2026, 'mes': 1},
      ]);
      await initial;
      final reload = controller.reload();
      service.reportRequests.last.completeError(StateError('offline'));

      expect(await reload, isFalse);
      expect(controller.activeReport.id, '2026-01');
      expect(controller.error, isA<StateError>());
    });

    test('distingue una respuesta vacía exitosa de una carga no disponible',
        () async {
      final service = FakeSyncService();
      final controller = makeSyncController(service);
      addTearDown(controller.dispose);

      final initial = controller.loadInitial();
      service.reportRequests.single.complete(const []);

      expect(await initial, isTrue);
      expect(controller.hasConfirmedReports, isFalse);
      expect(controller.error, isNull);
    });
  });

  group('ReportRealtimeController', () {
    test('reconecta al reanudar, descarta respuestas y evita duplicados',
        () async {
      final service = FakeRealtimeService();
      final received = <List<Map<String, dynamic>>>[];
      final controller = ReportRealtimeController(
        service: service,
        onRows: received.add,
      );
      addTearDown(controller.dispose);
      const first = ReportRealtimeTarget(id: 'one', name: 'Enero 2026');
      const second = ReportRealtimeTarget(id: 'two', name: 'Febrero 2026');

      final stale = controller.reconnect(first);
      await pumpEventQueue();
      final current = controller.reconnect(second);
      await pumpEventQueue();
      service.fetches['Febrero 2026']!.complete([
        {'nro_fila': 2},
      ]);
      await current;
      service.fetches['Enero 2026']!.complete([
        {'nro_fila': 1},
      ]);
      await stale;
      expect(controller.target?.id, 'two');
      expect(controller.lastRows, [
        {'nro_fila': 2},
      ]);
      expect(service.observeCounts['Febrero 2026'], 1);

      await controller.listen(second);
      expect(service.observeCounts['Febrero 2026'], 2);
      expect(service.cancelCounts['Febrero 2026'], 1);
    });

    test('pausa cancela y reanuda con una nueva suscripción', () async {
      final service = FakeRealtimeService();
      final controller = ReportRealtimeController(service: service);
      addTearDown(controller.dispose);
      const target = ReportRealtimeTarget(id: 'one', name: 'Enero 2026');

      await controller.listen(target);
      await controller.pause();
      expect(controller.connected, isFalse);
      expect(controller.foreground, isFalse);
      final resumed = controller.resume(target);
      await pumpEventQueue();
      service.fetches['Enero 2026']!.complete(const []);
      await resumed;
      expect(controller.connected, isTrue);
      expect(controller.foreground, isTrue);
      expect(service.observeCounts['Enero 2026'], 2);
    });

    test('error del canal conserva las últimas filas válidas', () async {
      final service = FakeRealtimeService();
      Object? receivedError;
      final controller = ReportRealtimeController(
        service: service,
        onError: (error) => receivedError = error,
      );
      addTearDown(controller.dispose);
      const target = ReportRealtimeTarget(id: 'one', name: 'Enero 2026');

      await controller.listen(target);
      final channel = service.channels['Enero 2026']!;
      channel.add([
        {'nro_fila': 1},
      ]);
      await pumpEventQueue();
      channel.addError(StateError('channel closed'));
      await pumpEventQueue();

      expect(controller.lastRows, [
        {'nro_fila': 1},
      ]);
      expect(receivedError, isA<StateError>());
    });

    test('dispose cancela y no ejecuta callbacks posteriores', () async {
      final service = FakeRealtimeService();
      var callbacks = 0;
      final controller = ReportRealtimeController(
        service: service,
        onRows: (_) => callbacks++,
      );
      const target = ReportRealtimeTarget(id: 'one', name: 'Enero 2026');

      await controller.listen(target);
      final channel = service.channels['Enero 2026']!;
      controller.dispose();
      channel.add([
        {'nro_fila': 1},
      ]);
      await pumpEventQueue();

      expect(callbacks, 0);
      expect(controller.connected, isFalse);
    });
  });
}
