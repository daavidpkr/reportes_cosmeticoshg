import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_filter_engine.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_summary_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const engine = ReportFilterEngine();
  const calculator = ReportSummaryCalculator();

  FilaVenta row(
    int number, {
    String reference = '',
    String customer = '',
    String seller = '',
    String date = '',
    double sale = 0,
    List<Abono>? payments,
    String status = 'normal',
    int? paymentTerm,
    DateTime? scheduledDate,
  }) =>
      FilaVenta(
        numero: number,
        referencia: reference,
        cliente: customer,
        vendedor: seller,
        fecha: date,
        venta: sale,
        operationalStatus: status,
        paymentTermDays: paymentTerm,
        scheduledDate: scheduledDate,
        abonos: payments,
      );

  List<int> numbers(List<MapEntry<int, FilaVenta>> entries) =>
      entries.map((entry) => entry.value.numero).toList();

  group('ReportFilterEngine', () {
    test('Todas y el pie excluyen posiciones vacías reservadas', () {
      final rows = [
        row(1, reference: 'FAC-001', sale: 100),
        row(2),
        row(3, reference: 'FAC-003', sale: 50),
      ];

      expect(reportDataRowCount(rows), 2);
      expect(
        engine
            .filter(
              rows: rows,
              criteria: const ReportFilterCriteria(),
            )
            .where((entry) => entry.value.tieneDatos),
        hasLength(2),
      );
    });

    test('normaliza texto, espacios y acentos', () {
      expect(ReportFilterEngine.normalizeSearch('  Áé  Ñandú  '), 'ae nandu');
    });

    test('admite búsqueda simple y múltiple separada por comas', () {
      final rows = [
        row(1, reference: 'FAC-001', customer: 'Ana'),
        row(2, reference: 'FAC-002', customer: 'Bruno'),
        row(3, reference: 'FAC-003', customer: 'Carla'),
      ];

      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(query: 'bruno'),
        )),
        [2],
      );
      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(query: 'fac-001, carla'),
        )),
        [1, 3],
      );
    });

    test('anuladas solo incluye operational_status, nunca el vendedor', () {
      final rows = [
        row(1, seller: 'ANUL', sale: 100, status: ''),
        row(2, seller: 'ANULADA', sale: 200, status: ''),
        row(3, seller: 'Ana', status: 'cancelled', sale: 300),
        row(4, seller: 'Ana', sale: 400),
      ];

      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(status: 'anuladas'),
        )),
        [3],
      );
      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(seller: 'ANULADA'),
        )),
        isEmpty,
      );
      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(
            seller: 'Ana',
            status: 'anuladas',
          ),
        )),
        [3],
      );
    });

    test('combina vendedor, estado, plazo y filtros de columna', () {
      final rows = [
        row(1,
            reference: '100',
            seller: '008',
            sale: 100,
            payments: [Abono(valor: 100)],
            paymentTerm: 30),
        row(2,
            reference: '200',
            seller: '008',
            sale: 100,
            // Pendientes is the canonical pending state; partial invoices are
            // intentionally excluded from this bucket.
            payments: [Abono()],
            paymentTerm: 30),
        row(3, reference: '300', seller: 'Bruno', sale: 100, paymentTerm: 15),
      ];

      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(
            seller: '008',
            status: 'pendientes',
            paymentTerm: '30',
            columnFilters: {'referencia': '200'},
          ),
        )),
        [2],
      );
    });

    test('Por cobrar incluye toda deuda positiva y no mezcla anuladas', () {
      final rows = [
        row(1, sale: 100, payments: [Abono(valor: 25), Abono()]),
        row(2, sale: 100, payments: [Abono(valor: 100), Abono()]),
        row(3,
            sale: 100,
            status: 'cancelled',
            payments: [Abono(valor: 25), Abono()]),
      ];

      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(status: 'por_cobrar'),
        )),
        [1],
      );
    });

    test('Vencidas incluye abonos parciales y Por cobrar las conserva', () {
      final rows = [
        row(1,
            sale: 100,
            payments: [Abono(valor: 25), Abono()],
            scheduledDate: DateTime(2026, 10, 31)),
        row(2, sale: 100, scheduledDate: DateTime(2027, 1, 1)),
      ];

      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: ReportFilterCriteria(
            status: 'vencidas',
            now: DateTime(2027, 1, 1),
          ),
        )),
        [1],
      );
      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: ReportFilterCriteria(
            status: 'por_cobrar',
            now: DateTime(2027, 1, 1),
          ),
        )),
        [1, 2],
      );
    });

    test('filtra por código aunque la fila tenga espacios y combina búsqueda',
        () {
      final rows = [
        row(1,
            reference: 'FAC-008-A',
            seller: ' 008 ',
            paymentTerm: 30,
            sale: 100),
        row(2,
            reference: 'FAC-008-B', seller: '009', paymentTerm: 30, sale: 200),
        row(3,
            reference: 'FAC-008-C', seller: '008', paymentTerm: 15, sale: 300),
      ];

      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(
            seller: '008',
            query: '008-C',
            paymentTerm: '15',
          ),
        )),
        [3],
      );
      final summary = calculator.calculate(rows);
      expect(summary.totalSales, 600);
      expect(rows.map((item) => item.vendedor), [' 008 ', '009', '008']);
    });

    test('ordena referencias ascendente y descendente sin perder filas vacías',
        () {
      final rows = [
        row(1, reference: '10'),
        row(2, reference: '2'),
        row(3),
      ];

      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(
            sortColumn: 'referencia',
          ),
        )),
        [2, 1, 3],
      );
      expect(
        numbers(engine.filter(
          rows: rows,
          criteria: const ReportFilterCriteria(
            sortColumn: 'referencia',
            sortAscending: false,
          ),
        )),
        [1, 2, 3],
      );
    });
  });

  group('ReportSummaryCalculator', () {
    test('conserva pagadas, abonadas, pendientes y atrasadas, excluye anuladas',
        () {
      final rows = [
        row(1, sale: 100, payments: [Abono(valor: 100)]),
        row(2, sale: 100, payments: [Abono(valor: 20)]),
        row(3, sale: 80, paymentTerm: 15),
        row(4, sale: 50, status: 'cancelled', payments: [Abono(valor: 50)]),
      ];

      final summary = calculator.calculate(rows);

      expect(summary.consideredRows, hasLength(4));
      expect(summary.totalSales, 280);
      expect(summary.totalCollections, 120);
      expect(summary.totalReceivable, 160);
    });

    test('devuelve una colección nueva de filas consideradas', () {
      final rows = [row(1, sale: 10)];
      final summary = calculator.calculate(rows);

      expect(summary.consideredRows, [same(rows.single)]);
      expect(identical(summary.consideredRows, rows), isFalse);
    });

    test('solo operational_status excluye anuladas', () {
      final summary = calculator.calculate([
        row(1, sale: 100, seller: 'ANULADA', status: 'normal'),
        row(2, sale: 200, status: 'cancelled', seller: '01 - Ana'),
      ]);

      expect(summary.totalSales, 100);
      expect(summary.totalCollections, 0);
      expect(summary.totalReceivable, 100);
    });
  });
}
