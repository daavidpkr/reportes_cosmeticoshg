import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/screens/reporte/report_invoice_table.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_responsive_layout.dart';

void main() {
  testWidgets('construye solo filas editables cercanas al viewport',
      (tester) async {
    var builtRows = 0;
    final rows = List<ReportInvoiceRow>.generate(
      1000,
      (index) => ReportInvoiceRow.lazy(
        status: ReportInvoiceRowStatus.normal,
        dataBuilder: (_) => const DataRow(cells: <DataCell>[]),
        customRowBuilder: (_) {
          builtRows++;
          return SizedBox(
            key: ValueKey('performance-row-$index'),
            height: 68,
            child: Text('$index'),
          );
        },
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 420,
            width: 1000,
            child: ReportInvoiceTable(
              mode: ReportInvoiceTableMode.editable,
              geometry: const ReportTableGeometry(
                availableWidth: 1000,
                minimumReadableWidth: 1000,
                clientWidth: 220,
                businessNameWidth: 205,
                sellerWidth: 115,
              ),
              scale: 1,
              headingFontSize: 11,
              dataFontSize: 13,
              rows: rows,
              headerBuilder: (label, _) => Text(label),
            ),
          ),
        ),
      ),
    );

    expect(builtRows, lessThan(1000));
    expect(find.byKey(const ValueKey('performance-row-999')), findsNothing);
  });
}
