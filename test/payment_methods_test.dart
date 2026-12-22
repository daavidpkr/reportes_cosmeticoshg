import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';

void main() {
  test('serializa métodos permitidos sin inventar históricos', () {
    final row = FilaVenta(
      numero: 1,
      venta: 30,
      abonos: [
        Abono(valor: 10, metodoPago: 'transferencia'),
        Abono(valor: 20),
      ],
    );
    final restored = FilaVenta.fromJson(row.toJson());
    expect(restored.abonos[0].metodoPago, 'transferencia');
    expect(restored.abonos[1].metodoPago, isNull);
    expect(etiquetaMetodoPago(null), '—');
    expect(etiquetaMetodoPago('efectivo'), 'Efectivo');
    expect(etiquetaMetodoPago('cheque'), 'Cheque');
  });

  testWidgets('el historial muestra el método real por índice', (tester) async {
    final invoice = FilaVenta(
      numero: 1,
      referencia: '1',
      venta: 30,
      abonos: [
        Abono(valor: 10, metodoPago: 'transferencia'),
        Abono(valor: 20, metodoPago: 'cheque'),
      ],
    );
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child: PaymentReceiptWidget(data: PaymentReceiptData(invoice: invoice)),
      ),
    ));
    expect(find.text('Transferencia'), findsOneWidget);
    expect(find.text('Cheque'), findsOneWidget);
    expect(find.text('Efectivo'), findsNothing);
    expect(find.text('Fecha no registrada'), findsNothing);
  });
}
