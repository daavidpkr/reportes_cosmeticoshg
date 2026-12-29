import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';
import 'package:cosmeticos_hg_reportes/widgets/payment_editor_dialog.dart';

void main() {
  test('serializa banco emisor por identificador y conserva cheques históricos',
      () {
    final cheque = Abono(
      valor: 10,
      metodoPago: 'cheque',
      numeroCheque: '123',
      bancoEmisorCheque: 'pichincha',
    );
    final restored = Abono.fromJson(cheque.toJson());
    expect(restored.bancoEmisorCheque, 'pichincha');
    expect(
        Abono(valor: 5, metodoPago: 'cheque', numeroCheque: '9')
            .bancoEmisorCheque,
        isNull);
    expect(bancosEmisoresCheque.map((bank) => bank.id), [
      'internacional',
      'austro',
      'pichincha',
      'pacifico',
      'produbanco',
    ]);
  });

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
    expect(etiquetaMetodoPago(null), 'Sin registrar');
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

  testWidgets('el selector muestra textos y orden responsive exactos',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => showPaymentEditorDialog(
              context: context,
              title: 'Editar abono',
              initialPayment: Abono(valor: 10),
              availableBalance: 20,
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Método de pago'), findsOneWidget);
    expect(find.text('Selecciona un método de pago.'), findsOneWidget);
    final labels = find.byType(ChoiceChip).evaluate().map((element) {
      final chip = element.widget as ChoiceChip;
      return (chip.label as Text).data;
    }).toList();
    expect(labels, ['Efectivo', 'Transferencia', 'Cheque']);
  });
}
