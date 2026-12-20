import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/config/organization_identity.dart';
import 'package:cosmeticos_hg_reportes/models/billing_customer.dart';
import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';

void main() {
  testWidgets('Factura relacionada mantiene columnas y ajusta valores largos',
      (tester) async {
    final invoice = FilaVenta(
      numero: 1,
      referencia: '000000001',
      numeroFactura: 'FACTURA-CON-UN-VALOR-LARGO-QUE-DEBE-AJUSTARSE',
      cliente: 'Cliente',
      fecha: '19/12/2026',
      venta: 100,
      abonos: [Abono(valor: 100, fecha: DateTime(2026, 12, 19))],
    );
    final data = PaymentReceiptData(
      invoice: invoice,
      organization: const OrganizationIdentity(
        organizationId: 'test',
        displayName: 'Cosméticos HG',
        legalName: 'Razón social',
        taxId: '123',
        address: 'Dirección',
      ),
      customer: const BillingCustomer(
        id: 'customer',
        name: 'Cliente',
        commercialName: 'Comercial',
        paymentTermDays: 30,
        address:
            'Una dirección suficientemente larga para envolver sin overflow',
      ),
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: PaymentReceiptWidget(data: data)),
      ),
    ));

    expect(find.text('Factura relacionada'), findsOneWidget);
    expect(find.text(invoice.numeroFactura), findsOneWidget);
    expect(find.byType(OverflowBar), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is SizedBox && widget.width == 148,
      ),
      findsWidgets,
    );
  });
}
