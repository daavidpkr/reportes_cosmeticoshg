import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('suma venta menos todos los abonos y conserva saldos cero', () {
    final cobros = calcularCobrosMensuales(
      reportes: [
        {'anio': 2025, 'mes': 12},
        {'anio': 2026, 'mes': 1},
        {'anio': 2026, 'mes': 7},
      ],
      filas: [
        {
          'mes_reporte': 'Diciembre 2025',
          'ref_fact': '001',
          'abonos': [100, 50],
        },
        {
          'mes_reporte': 'Enero 2026',
          'ref_fact': '002',
          'abonos': [245.50, 254.50],
        },
        {
          'mes_reporte': 'Julio 2026',
          'ref_fact': '003',
          'abonos': [100, 33.68, 200],
        },
      ],
      facturas: [
        {'ref_fact': '001', 'venta': 200},
        {'ref_fact': '002', 'venta': 500},
        {'ref_fact': '003', 'venta': 900},
      ],
    );

    expect(cobros.map((cobro) => cobro.nombre), [
      'Diciembre 2025',
      'Enero 2026',
      'Julio 2026',
    ]);
    expect(cobros[0].valorPorCobrar, 50);
    expect(cobros[1].valorPorCobrar, 0);
    expect(cobros[2].valorPorCobrar, closeTo(566.32, 0.000001));
  });

  test('solo devuelve reportes realmente creados', () {
    final cobros = calcularCobrosMensuales(
      reportes: [
        {'anio': 2026, 'mes': 5},
      ],
      filas: const [],
      facturas: const [],
    );

    expect(cobros, hasLength(1));
    expect(cobros.single.nombre, 'Mayo 2026');
    expect(cobros.single.valorPorCobrar, 0);
  });

  test('no duplica facturas y excluye anuladas del saldo mensual', () {
    final cobros = calcularCobrosMensuales(
      reportes: const [
        {'anio': 2026, 'mes': 9},
      ],
      filas: const [
        {
          'mes_reporte': 'Septiembre 2026',
          'ref_fact': '0010',
          'vendedor': '01 - Ana',
          'abonos': [25],
        },
        {
          'mes_reporte': 'Septiembre 2026',
          'ref_fact': '0010',
          'vendedor': '01 - Ana',
          'abonos': [25],
        },
        {
          'mes_reporte': 'Septiembre 2026',
          'ref_fact': '0011',
          'vendedor': 'ANULADA',
          'abonos': [],
        },
      ],
      facturas: const [
        {'ref_fact': '0010', 'venta': 100},
        {
          'ref_fact': '0011',
          'venta': 500,
          'operational_status': 'cancelled',
        },
      ],
    );

    expect(cobros.single.valorPorCobrar, 75);
  });

  test('interpreta agregados históricos del servidor', () {
    final aggregates = ReportAggregates.fromJson(const {
      'historical_nail_polish': 42,
      'historical_sales': 1234.5,
      'total_receivable': 321.25,
    });

    expect(aggregates.historicalNailPolish, 42);
    expect(aggregates.historicalSales, 1234.5);
    expect(aggregates.totalReceivable, 321.25);
  });

  test('selecciona el mes canónico por año y mes y calcula cobros', () {
    final resumen = ReportesMensualesResumen.fromJson(const {
      'total_sales': 19333.21,
      'total_receivable': 5272.85,
      'invoice_count': 32,
      'months': [
        {'year': 2025, 'month': 12, 'sales': 100, 'receivable': 40},
        {'year': 2026, 'month': 12, 'sales': 1919.78, 'receivable': 1493.01},
      ],
    });

    final december = resumen.paraPeriodo(2026, 12)!;
    expect(december.valorVentas, 1919.78);
    expect(december.valorPorCobrar, 1493.01);
    expect((december.valorVentas - december.valorPorCobrar).toStringAsFixed(2),
        '426.77');
    expect(resumen.paraPeriodo(2026, 11), isNull);
  });
  test('excluye cancelled por operational_status aunque vendedor sea nulo', () {
    final cobros = calcularCobrosMensuales(
      reportes: const [
        {'anio': 2026, 'mes': 10},
      ],
      filas: const [
        {
          'mes_reporte': 'Octubre 2026',
          'ref_fact': '903',
          'vendedor': null,
          'abonos': [],
        },
      ],
      facturas: const [
        {'ref_fact': '903', 'venta': 120, 'operational_status': 'cancelled'},
      ],
    );
    expect(cobros.single.valorPorCobrar, 0);
  });

  test('agrupa ventas y cartera por fecha de emisión y conserva cero mensual',
      () {
    final resumen = calcularReportesMensuales(
      meses: const [
        {'anio': 2026, 'mes': 11},
        {'anio': 2026, 'mes': 12},
      ],
      facturas: const [
        {
          'ref_fact': '000000897',
          'fecha': '2026-12-05',
          'venta': 262.32,
          'operational_status': 'cancelled',
        },
        {'ref_fact': '000000898', 'fecha': '2026-12-10', 'venta': 1904.42},
        {
          'ref_fact': '000000899',
          'fecha': '2026-12-10',
          'venta': 15.36,
          'operational_status': 'pending_verification',
        },
      ],
      filas: const [
        {
          'ref_fact': '000000897',
          'mes_reporte': 'Noviembre 2026',
          'vendedor': null,
          'abonos': []
        },
        {
          'ref_fact': '000000898',
          'mes_reporte': 'Diciembre 2026',
          'vendedor': 'pending_verification',
          'abonos': [426.77]
        },
      ],
    );

    expect(resumen.totalVentas, 1919.78);
    expect(resumen.totalPorCobrar, 1493.01);
    expect(resumen.meses.map((month) => month.nombre), [
      'Noviembre 2026',
      'Diciembre 2026',
    ]);
    expect(resumen.meses[0].valorVentas, 0);
    expect(resumen.meses[1].valorVentas, 1919.78);
    expect(resumen.meses[1].valorPorCobrar, 1493.01);
  });

  test('una referencia duplicada usa una sola fila de pagos y una sola venta',
      () {
    final resumen = calcularReportesMensuales(
      meses: const [],
      facturas: const [
        {'ref_fact': '0001', 'fecha': '2026-12-01', 'venta': 100},
      ],
      filas: const [
        {
          'ref_fact': '0001',
          'mes_reporte': 'Noviembre 2026',
          'abonos': [10]
        },
        {
          'ref_fact': '0001',
          'mes_reporte': 'Diciembre 2026',
          'abonos': [20]
        },
      ],
    );
    expect(resumen.totalVentas, 100);
    expect(resumen.totalPorCobrar, 80);
  });
}
