import 'package:flutter_test/flutter_test.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';

void main() {
  test('hydrates canonical payment dates and preserves historical nulls', () {
    final rows = construirFilasConsolidadas(
      filas: const [
        {
          'mes_reporte': 'Diciembre 2026',
          'nro_fila': 15,
          'ref_fact': '000000895',
          'vendedor': 'V1',
          'abonos': [12.50, 4.25],
          'numeros_recibo': [null, 42],
          'comentarios_abonos': [null, 'Efectivo'],
          'fechas_abonos': ['2026-12-20', null],
        },
      ],
      facturas: const [
        {
          'ref_fact': '000000895',
          'nro_fact': '000000895',
          'cliente': 'Cliente',
          'nombre_comercial': 'Comercial',
          'fecha': '2026-12-01',
          'venta': 20,
        },
      ],
    );

    expect(rows.single.abonos[0].fecha, DateTime(2026, 12, 20));
    expect(rows.single.abonos[1].fecha, isNull);
    expect(rows.single.abonos[0].numeroRecibo, isNull);
    expect(rows.single.abonos[1].comentario, 'Efectivo');
  });
}
