import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/models/factura.dart';
import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_invoice_controller.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_period_controller.dart';
import 'package:cosmeticos_hg_reportes/services/facturas_store.dart';
import 'package:cosmeticos_hg_reportes/services/reportes_store.dart';
import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';

class FakePeriodStore implements ReportPeriodStore {
  FakePeriodStore(List<ReporteMensual> initial)
      : reports = initial,
        _active = initial.first;

  @override
  final List<ReporteMensual> reports;
  ReporteMensual _active;
  String? persistedId;

  @override
  ReporteMensual get active => _active;

  @override
  Future<void> restore() async {
    if (persistedId == null) return;
    _active = reports.firstWhere((report) => report.id == persistedId);
  }

  @override
  bool create(int year, int month) {
    if (reports.any((report) => report.anio == year && report.mes == month)) {
      return false;
    }
    _active = ReporteMensual(anio: year, mes: month);
    reports.add(_active);
    return true;
  }

  @override
  void activate(ReporteMensual report) => _active = report;

  @override
  ReporteMensual removeActive() {
    final removed = _active;
    reports.remove(removed);
    _active = reports.last;
    return removed;
  }

  @override
  Future<void> persistActive() async => persistedId = _active.id;
}

class FakePeriodService implements ReportPeriodService {
  bool fail = false;
  final created = <String>[];
  final deleted = <String>[];

  void _maybeFail() {
    if (fail) throw StateError('persistence failed');
  }

  @override
  Future<void> createReport(int year, int month) async {
    _maybeFail();
    created.add('$year-$month');
  }

  @override
  Future<void> deleteReport(int year, int month) async {
    _maybeFail();
    deleted.add('$year-$month');
  }

  @override
  Future<void> deleteRows(String reportName) async {
    _maybeFail();
    deleted.add(reportName);
  }
}

class FakeInvoiceService implements ReportInvoiceService {
  bool fail = false;
  final saved = <FilaVenta>[];
  Factura? canonical;
  final reactivated = <String>[];
  final cancelled = <String>[];

  @override
  Future<void> reactivateInvoice(
    String reference,
    String sellerCode,
    String reportName,
    int rowNumber,
  ) async {
    if (fail) throw StateError('persistence failed');
    reactivated.add('$reference:$sellerCode');
  }

  @override
  Future<void> cancelInvoice(
    String reference,
    InvoiceCancellation cancellation,
    String reportName,
    int rowNumber,
  ) async {
    if (fail) throw StateError('persistence failed');
    cancelled.add('$reference:$reportName:$rowNumber');
  }

  @override
  Future<void> deleteMasterInvoice(String reference) async {
    if (fail) throw StateError('persistence failed');
  }

  @override
  Future<Factura?> findCanonical(String reference) async => canonical;

  @override
  Future<FilaVenta> saveRow(FilaVenta row, String reportName) async {
    if (fail) throw StateError('persistence failed');
    saved.add(row);
    return row;
  }
}

class FakeSellerSource implements ReportSellerSource {
  FakeSellerSource([
    this._sellers = const [
      Vendedor(codigo: '01', nombre: 'Ana'),
      Vendedor(codigo: '008', nombre: 'Esteban Tamayo'),
    ],
  ]);

  final List<Vendedor> _sellers;

  @override
  List<Vendedor> get sellers => _sellers;
}

void main() {
  group('ReportPeriodController', () {
    late FakePeriodStore store;
    late FakePeriodService service;
    late ReportPeriodController controller;

    setUp(() {
      store = FakePeriodStore([
        ReporteMensual(anio: 2026, mes: 1),
        ReporteMensual(anio: 2026, mes: 2),
      ]);
      service = FakePeriodService();
      controller = ReportPeriodController(store: store, service: service);
    });

    test('restores, creates, activates and persists the selected month',
        () async {
      await controller.activate(store.reports[1]);
      expect(store.persistedId, '2026-02');
      await controller.create(2026, 3);
      expect(controller.active.id, '2026-03');
      expect(service.created, ['2026-3']);
    });

    test('deletes with a safe replacement and blocks deleting the only report',
        () async {
      await controller.deleteActive();
      expect(controller.active.id, '2026-02');
      final only = FakePeriodStore([ReporteMensual(anio: 2026, mes: 1)]);
      final blocked = ReportPeriodController(
        store: only,
        service: service,
      );
      expect(await blocked.deleteActive(), isFalse);
      expect(only.reports, hasLength(1));
    });

    test('does not change local period after persistence failure', () async {
      service.fail = true;
      await expectLater(controller.create(2026, 3), throwsStateError);
      expect(controller.reports, hasLength(2));
    });
  });

  group('ReportInvoiceController', () {
    late FakeInvoiceService service;
    late ReportInvoiceController controller;
    late List<FilaVenta> rows;

    setUp(() {
      service = FakeInvoiceService();
      rows = [
        FilaVenta(numero: 8, referencia: '001', venta: 10),
        FilaVenta(numero: 9),
      ];
      controller = ReportInvoiceController(
        invoices: FacturasStore.instance,
        sellers: FakeSellerSource(),
        service: service,
      );
    });

    test('normalizes rows and preserves a trailing empty row', () {
      final normalized = controller.normalizeRows(rows);
      expect(normalized.map((row) => row.numero), [1, 2]);
      expect(normalized.last.tieneDatos, isFalse);
    });

    test('rolls back seller and nail polish after a persistence error',
        () async {
      final row = rows.first;
      service.fail = true;
      expect(
        await controller.updateSeller(rows, row, 'Alice', 'Enero 2026'),
        isFalse,
      );
      expect(row.vendedor, isEmpty);
      expect(
        await controller.updateNailPolish(rows, row, 3, 'Enero 2026'),
        isFalse,
      );
      expect(row.esmalte, 0);
    });

    test('saves rows and completes them from the canonical invoice', () async {
      final row = rows.first;
      expect(await controller.saveRow(row, 'Enero 2026'), isTrue);
      service.canonical = const Factura(
        cliente: 'Cliente',
        nombreComercial: 'Comercial',
        fecha: '2026-01-01',
        secuencial: '001',
        total: 25,
      );
      expect(await controller.completeFromCanonical(row, '001'), isTrue);
      expect(row.cliente, 'Cliente');
      expect(row.venta, 25);
    });

    test('edita vendedor de anulada sin tocar estado ni finanzas', () async {
      final row = FilaVenta(
        numero: 8,
        referencia: '001',
        vendedor: 'ANULADA',
        operationalStatus: 'cancelled',
        venta: 120,
        esmalte: 4,
        abonos: [Abono(valor: 20), Abono()],
      );
      rows
        ..clear()
        ..addAll([row, FilaVenta(numero: 9)]);

      expect(
        await controller.updateSeller(rows, row, '01', 'Enero 2026'),
        isTrue,
      );
      expect(row.vendedor, '01');
      expect(row.operationalStatus, 'cancelled');
      expect(row.venta, 120);
      expect(row.esmalte, 4);
      expect(row.totalAbonos, 20);

      expect(
        await controller.updateSeller(
          rows,
          row,
          '008 - Esteban Tamayo',
          'Enero 2026',
        ),
        isTrue,
      );
      expect(row.vendedor, '008');
      expect(row.operationalStatus, 'cancelled');
      expect(service.saved[1].vendedor, '008');

      expect(
        await controller.updateSeller(rows, row, 'ANULADA', 'Enero 2026'),
        isTrue,
      );
      expect(row.vendedor, isEmpty);
      expect(row.operationalStatus, 'cancelled');
      expect(row.totalAbonos, 20);
      expect(service.saved, hasLength(3));
      expect(service.saved.last.vendedor, isEmpty);
      final reloaded = FilaVenta.fromJson(service.saved.last.toJson());
      expect(reloaded.vendedor, isEmpty);
      expect(reloaded.anulada, isTrue);
      expect(reloaded.totalAbonos, 20);
    });

    test('reactiva por el camino canónico y conserva abonos y esmaltes',
        () async {
      final row = FilaVenta(
        numero: 8,
        referencia: '001',
        vendedor: 'ANULADA',
        operationalStatus: 'cancelled',
        venta: 120,
        esmalte: 4,
        abonos: [Abono(valor: 20), Abono()],
      );
      rows
        ..clear()
        ..addAll([row, FilaVenta(numero: 9)]);

      expect(
        await controller.reactivateSeller(rows, row, '01', 'Enero 2026'),
        isTrue,
      );
      expect(service.reactivated, ['001:01']);
      expect(row.operationalStatus, 'normal');
      expect(row.vendedor, '01');
      expect(row.totalAbonos, 20);
      expect(row.esmalte, 4);
    });

    test('anula solo después del RPC y conserva toda la historia financiera',
        () async {
      final row = FilaVenta(
        numero: 8,
        referencia: '001',
        vendedor: '01',
        operationalStatus: 'normal',
        venta: 120,
        fecha: '2026-01-01',
        esmalte: 4,
        abonos: [
          Abono(valor: 20, numeroRecibo: 7, comentario: 'Transferencia'),
          Abono()
        ],
      );
      rows
        ..clear()
        ..addAll([row, FilaVenta(numero: 9)]);
      const cancellation = InvoiceCancellation(
        status: InvoiceOperationalStatus.cancelled,
        method: InvoiceCancellationMethod.sri,
      );

      service.fail = true;
      expect(
          await controller.cancelSeller(rows, row, cancellation, 'Enero 2026'),
          isFalse);
      expect(row.operationalStatus, 'normal');
      expect(row.vendedor, '01');
      expect(row.totalAbonos, 20);

      service.fail = false;
      expect(
          await controller.cancelSeller(rows, row, cancellation, 'Enero 2026'),
          isTrue);
      expect(service.cancelled, ['001:Enero 2026:8']);
      expect(row.operationalStatus, 'cancelled');
      expect(row.vendedor, isEmpty);
      expect(row.venta, 120);
      expect(row.esmalte, 4);
      expect(row.totalAbonos, 20);
    });

    test('no permite reactivar sin RPC autorizado', () async {
      final row = FilaVenta(
        numero: 8,
        referencia: '001',
        vendedor: 'ANULADA',
        operationalStatus: 'cancelled',
      );
      rows
        ..clear()
        ..addAll([row, FilaVenta(numero: 9)]);
      expect(
          await controller.updateSeller(rows, row, '01', 'Enero 2026'), isTrue);
      expect(row.operationalStatus, 'cancelled');
      expect(service.reactivated, isEmpty);
    });
  });
}
