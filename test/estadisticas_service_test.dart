import 'package:cosmeticos_hg_reportes/services/estadisticas_service.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_summary_calculator.dart';
import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'usa el snapshot canónico aunque falte la fila operativa y excluye anuladas',
      () {
    final data = construirEstadisticasDesdeSnapshot(
      snapshot: const [
        {
          'ref_fact': '685',
          'invoice_date': '2026-08-10',
          'sale': 37.40,
          'paid': 0,
          'nail_polish': 2,
          'cancelled': false,
        },
        {
          'ref_fact': '686',
          'invoice_date': '2026-08-11',
          'sale': 8.69,
          'paid': 8.69,
          'nail_polish': 1,
          'cancelled': false,
        },
        {
          'ref_fact': '594',
          'invoice_date': '2026-07-01',
          'sale': 21.90,
          'paid': 21.90,
          'nail_polish': 9,
          'cancelled': true,
        },
      ],
      filas: const [],
      facturas: const [
        {'ref_fact': '685', 'cliente': 'A'},
        {'ref_fact': '686', 'cliente': 'B'},
        {'ref_fact': '594', 'cliente': 'C'},
      ],
    );

    expect(
      data.resumen(const PeriodoEstadisticas.todo()).ventas,
      closeTo(46.09, .000001),
    );
    expect(
      data.resumen(const PeriodoEstadisticas.todo()).cobrado,
      closeTo(8.69, .000001),
    );
    expect(data.resumen(const PeriodoEstadisticas.todo()).facturas, 2);
    expect(data.resumen(const PeriodoEstadisticas.todo()).esmaltes, 3);
    expect(
      data.resumen(const PeriodoEstadisticas.mes(2026, 8)).ventas,
      closeTo(46.09, .000001),
    );
    expect(
      data.evolucion(const PeriodoEstadisticas.todo()).single.ventas,
      closeTo(46.09, .000001),
    );
  });

  test('reconcilia Reporte de ventas, mensual y Estadísticas por periodo', () {
    const snapshot = [
      {
        'ref_fact': '685',
        'invoice_date': '2026-08-10',
        'sale': 37.40,
        'paid': 0,
        'nail_polish': 2,
        'cancelled': false
      },
      {
        'ref_fact': '686',
        'invoice_date': '2026-08-11',
        'sale': 8.69,
        'paid': 8.69,
        'nail_polish': 1,
        'cancelled': false
      },
      {
        'ref_fact': '594',
        'invoice_date': '2026-07-01',
        'sale': 21.90,
        'paid': 21.90,
        'nail_polish': 9,
        'cancelled': true
      },
    ];
    const facturas = [
      {
        'ref_fact': '685',
        'cliente': 'A',
        'fecha': '2026-08-10',
        'venta': 37.40
      },
      {'ref_fact': '686', 'cliente': 'B', 'fecha': '2026-08-11', 'venta': 8.69},
      {
        'ref_fact': '594',
        'cliente': 'C',
        'fecha': '2026-07-01',
        'venta': 21.90,
        'operational_status': 'cancelled'
      },
    ];
    final estadisticas = construirEstadisticasDesdeSnapshot(
      snapshot: snapshot,
      filas: const [],
      facturas: facturas,
    );
    final mensual = calcularReportesMensuales(
      meses: const [
        {'anio': 2026, 'mes': 7},
        {'anio': 2026, 'mes': 8},
      ],
      facturas: facturas,
      filas: const [
        {
          'ref_fact': '594',
          'mes_reporte': 'Julio 2026',
          'abonos': [21.90]
        },
      ],
    );
    final reporte = const ReportSummaryCalculator().calculate([
      FilaVenta(numero: 1, referencia: '685', venta: 37.40),
      FilaVenta(
          numero: 2,
          referencia: '686',
          venta: 8.69,
          abonos: [Abono(valor: 8.69)]),
      FilaVenta(
          numero: 3,
          referencia: '594',
          venta: 21.90,
          operationalStatus: 'cancelled',
          abonos: [Abono(valor: 21.90)]),
    ]);
    final historico = estadisticas.resumen(const PeriodoEstadisticas.todo());
    expect(historico.ventas, closeTo(reporte.totalSales, .000001));
    expect(historico.cobrado, closeTo(reporte.totalCollections, .000001));
    expect(historico.porCobrar, closeTo(reporte.totalReceivable, .000001));
    expect(historico.ventas, closeTo(mensual.totalVentas, .000001));
    expect(mensual.facturasImplicadas, historico.facturas);
    expect(
      mensual.meses.map((m) => m.valorVentas).fold<double>(0, (a, b) => a + b),
      closeTo(historico.ventas, .000001),
    );
    expect(
      estadisticas.resumen(const PeriodoEstadisticas.mes(2026, 7)).ventas,
      0,
    );
    expect(
      estadisticas.resumen(const PeriodoEstadisticas.mes(2026, 8)).ventas,
      closeTo(historico.ventas, .000001),
    );
  });

  final data = construirEstadisticas(
    reportes: const [
      {'anio': 2026, 'mes': 7},
      {'anio': 2026, 'mes': 8},
      {'anio': 2026, 'mes': 8},
    ],
    filas: const [
      {
        'mes_reporte': 'Julio 2026',
        'ref_fact': '1',
        'vendedor': '01 - Ana',
        'esmaltes': 2,
        'abonos': [100],
      },
      {
        'mes_reporte': 'Agosto 2026',
        'ref_fact': '2',
        'vendedor': '01 - Ana',
        'esmaltes': 4,
        'abonos': [100, 33.68, 200],
      },
      {
        'mes_reporte': 'Agosto 2026',
        'ref_fact': '3',
        'vendedor': '02 - Luz',
        'esmaltes': 1,
        'abonos': [50],
      },
    ],
    facturas: const [
      {
        'ref_fact': '1',
        'cliente': 'Ruth Sánchez',
        'fecha': '07/07/2026',
        'venta': 200,
      },
      {
        'ref_fact': '2',
        'cliente': 'Ruth Sánchez',
        'fecha': '05/08/2026',
        'venta': 900,
      },
      {
        'ref_fact': '3',
        'cliente': '  RUTH   SÁNCHEZ ',
        'fecha': '12/08/2026',
        'venta': 100,
      },
    ],
  );

  test('mantiene ventas, todos los abonos y saldo del reporte', () {
    final r = data.resumen(const PeriodoEstadisticas.mes(2026, 8));
    expect(r.ventas, 1000);
    expect(r.cobrado, closeTo(383.68, .000001));
    expect(r.porCobrar, closeTo(616.32, .000001));
    expect(r.facturas, 2);
    expect(r.clientes, 1);
    expect(r.esmaltes, 5);
    expect(r.ticketPromedio, 500);
  });

  test('filtra año e histórico y encuentra período anterior', () {
    expect(data.periodos.map((periodo) => periodo.id), ['2026-07', '2026-08']);
    expect(
      data.periodos.map((periodo) => periodo.anio).toSet(),
      {2026},
    );
    expect(data.resumen(const PeriodoEstadisticas.anio(2026)).ventas, 1200);
    expect(data.resumen(const PeriodoEstadisticas.todo()).facturas, 3);
    expect(
      data.anterior(const PeriodoEstadisticas.mes(2026, 8))!.id,
      '2026-07',
    );
  });

  test('agrupa clientes, ordena vendedores y promedia fechas reales', () {
    const agosto = PeriodoEstadisticas.mes(2026, 8);
    expect(data.clientesTop(agosto), hasLength(1));
    expect(data.vendedores(agosto).first.nombre, '01 - Ana');
    final promedios = data.promedioPorDia(agosto);
    expect(promedios[2].promedio, 500); // dos miércoles distintos
    expect(data.mayorVenta(agosto)!.referencia, '2');
  });

  test('evita divisiones inválidas en períodos vacíos', () {
    final r = data.resumen(const PeriodoEstadisticas.mes(2025, 1));
    expect(r.ticketPromedio, 0);
    expect(r.porcentajeCobranza, 0);
  });
}
