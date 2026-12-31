import 'package:cosmeticos_hg_reportes/screens/reporte/report_editable_invoice_row.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_invoice_table.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_responsive_layout.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_mobile_invoice_card.dart';
import 'package:cosmeticos_hg_reportes/widgets/hg_menu_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('cancelled muestra No aplica/— y bloquea todos los abonos',
      (tester) async {
    final data = ReportEditableInvoiceRowData(
      number: 903,
      reference: '903',
      customer: 'Cliente',
      businessName: 'Cliente',
      customerId: null,
      date: '2026-01-01',
      invoiceNumber: 'F-903',
      seller: '',
      cancelledSellerOption: 'ANULADA',
      nailPolish: 0,
      sale: 120,
      cancelled: true,
      totalPayments: 0,
      balance: 120,
      status: ReportInvoiceRowStatus.cancelled,
      payments: const [
        (value: 0.0, receipt: null, comment: ''),
        (value: 0.0, receipt: null, comment: ''),
      ],
      sellers: const [
        (value: '01', label: '01 - Ana', selectedLabel: '01 - Ana'),
      ],
      geometry: ReportResponsiveLayout.forWidth(1024).table,
      scale: .78,
    );
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Builder(
            builder: (context) {
              final widget = ReportEditableInvoiceRow(
                data: data,
                onSellerChanged: (_) {},
                onNailPolishChanged: (_) {},
                onPaymentPressed: (_) {},
                onAdditionalPayments: () {},
              );
              return DataTable(
                columns: List.generate(ReportInvoiceTable.columnLabels.length,
                    (index) => DataColumn(label: Text('$index'))),
                rows: [widget.row(context).data],
              );
            },
          ),
        ),
      ),
    ));
    expect(find.text('ANULADA'), findsWidgets);
    expect(find.text('—'), findsOneWidget);
    expect(find.byType(HgSelectField<String>), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    for (final button
        in tester.widgetList<OutlinedButton>(find.byType(OutlinedButton))) {
      expect(button.onPressed, isNull);
    }
    expect(find.byType(IconButton), findsNothing);
  });

  test('cancelled usa bordes semánticos accesibles por tema', () {
    expect(
      reportInvoiceRowBorderForBrightness(
          Brightness.light, ReportInvoiceRowStatus.cancelled),
      const Color(0xFF9A2945),
    );
    expect(
      reportInvoiceRowBorderForBrightness(
          Brightness.dark, ReportInvoiceRowStatus.cancelled),
      const Color(0xFFE17A91),
    );
  });

  testWidgets('móvil muestra ANULADA también para una factura normal',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ReportMobileInvoiceCard(
          data: ReportMobileInvoiceCardData(
            number: 1,
            customerName: 'Cliente',
            reference: '001',
            invoiceNumber: 'F-001',
            balance: 100,
            cancelled: false,
            paid: false,
            partialPayment: false,
            seller: '01',
            sellerDisplay: '01 - Ana',
            sellers: const [
              (value: '01', label: '01 - Ana', selectedLabel: '01 - Ana'),
            ],
            onSellerChanged: (_) {},
          ),
        ),
      ),
    ));
    expect(find.text('Vendedor: ANULADA'), findsNothing);
    await tester.tap(find.byType(HgSelectButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Vendedor: ANULADA'), findsOneWidget);
  });
}
