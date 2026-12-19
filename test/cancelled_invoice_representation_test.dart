import 'package:cosmeticos_hg_reportes/screens/reporte/report_editable_invoice_row.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_invoice_table.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_responsive_layout.dart';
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
                columns: List.generate(
                    14, (index) => DataColumn(label: Text('$index'))),
                rows: [widget.row(context).data],
              );
            },
          ),
        ),
      ),
    ));
    expect(find.text('ANULADA'), findsWidgets);
    expect(find.text('—'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(find.byType(OutlinedButton), findsNWidgets(2));
    for (final button
        in tester.widgetList<OutlinedButton>(find.byType(OutlinedButton))) {
      expect(button.onPressed, isNull);
    }
    expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
  });

  test('cancelled conserva borde fluorescente en claro y oscuro', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      expect(
        reportInvoiceRowBorderForBrightness(
            brightness, ReportInvoiceRowStatus.cancelled),
        const Color(0xFFFF1744),
      );
    }
  });
}
