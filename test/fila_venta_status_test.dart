import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('estados de factura', () {
    test('cancelled estructurado determina la anulación', () {
      final row = FilaVenta(
        numero: 1,
        vendedor: 'ANULADA',
        operationalStatus: 'cancelled',
        venta: 100,
        abonos: [Abono(valor: 20)],
      );

      expect(row.anulada, isTrue);
      expect(row.pagada, isFalse);
      expect(row.abonoParcial, isFalse);
      expect(row.vendedorVisible, 'No aplica');
      expect(row.toJson()['vendedor'], 'ANULADA');
    });

    test('texto de vendedor no convierte una fila normal en anulada', () {
      final row = FilaVenta(numero: 1, vendedor: 'ANULADA', venta: 100);

      expect(row.anulada, isFalse);
      expect(row.vendedorVisible, 'ANULADA');
    });

    test('solo el abono mayor que cero con saldo pendiente es parcial', () {
      FilaVenta row(List<Abono> payments) => FilaVenta(
            numero: 1,
            vendedor: '01 - Ana',
            venta: 100,
            abonos: payments,
          );

      expect(row([Abono()]).abonoParcial, isFalse);
      expect(row([Abono(valor: 20)]).abonoParcial, isTrue);
      expect(row([Abono(valor: 100)]).abonoParcial, isFalse);
    });
  });
}
