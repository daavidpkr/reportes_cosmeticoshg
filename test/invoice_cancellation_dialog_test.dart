import 'package:cosmeticos_hg_reportes/models/factura.dart';
import 'package:cosmeticos_hg_reportes/widgets/invoice_cancellation_dialog.dart';
import 'package:cosmeticos_hg_reportes/widgets/hg_menu_widgets.dart';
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

  testWidgets('nota de crédito exige número y conserva ceros y separadores',
      (tester) async {
    InvoiceCancellation? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => FilledButton(
          onPressed: () async {
            result = await showInvoiceCancellationDialog(
              context,
              reference: '002',
            );
          },
          child: const Text('Abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HgSelectField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nota de crédito').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar estado'));
    await tester.pump();
    expect(find.text('Ingresa el número de nota de crédito.'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(find.byType(TextField).first, '  000-0123  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar estado'));
    await tester.pumpAndSettle();
    expect(result?.creditNoteNumber, '000-0123');
  });

  testWidgets('SRI no exige ni conserva un número de nota', (tester) async {
    InvoiceCancellation? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => FilledButton(
          onPressed: () async => result = await showInvoiceCancellationDialog(
            context,
            reference: '003',
          ),
          child: const Text('Abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(HgSelectField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nota de crédito').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '000-9');
    await tester.tap(find.byType(HgSelectField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anulada en SRI').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar estado'));
    await tester.pumpAndSettle();
    expect(result?.method, InvoiceCancellationMethod.sri);
    expect(result?.creditNoteNumber, isNull);
  });
}
