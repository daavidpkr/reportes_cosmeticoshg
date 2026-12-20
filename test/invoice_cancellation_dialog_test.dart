import 'package:cosmeticos_hg_reportes/models/factura.dart';
import 'package:cosmeticos_hg_reportes/widgets/invoice_cancellation_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('cancelar no devuelve estado y confirmar devuelve el mismo flujo',
      (tester) async {
    InvoiceCancellation? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => FilledButton(
          onPressed: () async {
            result = await showInvoiceCancellationDialog(
              context,
              reference: '001',
            );
          },
          child: const Text('Abrir'),
        ),
      ),
    ));

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isNull);

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar estado'));
    await tester.pumpAndSettle();
    expect(result?.status, InvoiceOperationalStatus.cancelled);
    expect(result?.method, InvoiceCancellationMethod.sri);
    expect(result?.confirmedAt, isNotNull);
  });
}
