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

    test('el texto ANULADA no determina el estado operativo', () {
      final row = FilaVenta(
        numero: 1,
        vendedor: 'ANULADA',
        operationalStatus: '',
        venta: 100,
      );

      expect(row.anulada, isFalse);
      expect(row.vendedorVisible, 'ANULADA');
    });

    test('un estado normal no se vuelve anulado por un marcador residual', () {
      expect(
        esAnulada(operationalStatus: 'normal', vendedor: 'ANULADA'),
        isFalse,
      );
    });

    test('cancelled conserva abonos históricos sin habilitar finanzas', () {
      final row = FilaVenta(
        numero: 1,
        operationalStatus: 'cancelled',
        vendedor: '008',
        venta: 100,
        abonos: [Abono(valor: 20)],
      );

      expect(row.totalAbonos, 20);
      expect(row.anulada, isTrue);
      expect(row.pagada, isFalse);
      expect(row.abonoParcial, isFalse);
      expect(row.saldoMatematicoHistorico, 80);
      expect(row.saldoExigible, 0);
      expect(row.saldo, 0);
    });

    test('saldo exigible diferencia historia matemática de cartera', () {
      final row = FilaVenta(
        numero: 1,
        operationalStatus: 'cancelled',
        venta: 100,
        abonos: [Abono(valor: 20)],
      );
      expect(row.saldoMatematicoHistorico, 80);
      expect(row.saldoExigible, 0);
    });

    test('esAnulada solo acepta operational_status', () {
      expect(esAnulada(vendedor: '  anul  '), isFalse);
      expect(esAnulada(vendedor: ' AnUlAdA '), isFalse);
      expect(vendedorPersistible(' ANUL '), isEmpty);
      expect(vendedorPersistible(' 01 '), '01');
      expect(
        esAnulada(operationalStatus: ' CANCELLED ', vendedor: '01 - Ana'),
        isTrue,
      );
      expect(
        esAnulada(operationalStatus: 'normal', vendedor: '01 - Ana'),
        isFalse,
      );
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
