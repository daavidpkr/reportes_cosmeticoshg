import 'package:cosmeticos_hg_reportes/models/customer_history.dart';
import 'package:cosmeticos_hg_reportes/widgets/customer_invoice_mini_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CustomerHistoryInvoice invoice(
          {required String number, required bool overdue}) =>
      CustomerHistoryInvoice(
        reference: number,
        invoiceNumber: number,
        date: DateTime(2026, 1, 2),
        seller: 'Vendedor',
        reportMonth: '2026-01',
        sale: 100,
        paid: overdue ? 25 : 100,
        balance: overdue ? 75 : 0,
        cancelled: false,
        overdue: overdue,
        reminderDate: DateTime(2026, 1, 20),
        payments: const [],
      );

  testWidgets('muestra solo el contrato visual de facturas atrasadas',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CustomerInvoiceMiniPanel(
          overdueOnly: true,
          invoices: [invoice(number: 'F-001', overdue: true)],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Facturas atrasadas'), findsOneWidget);
    expect(find.text('1 facturas vencidas'), findsOneWidget);
    expect(find.text(r'Saldo atrasado: $75.00'), findsOneWidget);
    expect(find.text('Factura F-001'), findsOneWidget);
    expect(find.textContaining('Estado: Atrasada'), findsOneWidget);
    expect(find.textContaining('Vencimiento:'), findsOneWidget);
  });

  testWidgets('muestra estado vacío sin inventar facturas', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: CustomerInvoiceMiniPanel(overdueOnly: true, invoices: []),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('No hay facturas atrasadas'), findsOneWidget);
    expect(find.textContaining('Factura '), findsNothing);
  });
}
