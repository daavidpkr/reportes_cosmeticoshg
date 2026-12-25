import 'package:cosmeticos_hg_reportes/screens/reporte/report_summary_cards.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('contraer mantiene Ventas del mes y permite restaurar detalle',
      (tester) async {
    var showDetail = true;

    Widget buildSummary() => MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: ReportMobileSummary(
                historicalAggregates: const ReportAggregates(
                  historicalNailPolish: 12,
                  historicalSales: 500,
                  totalReceivable: 100,
                ),
                monthlyValues: const ['\$100.00', '\$60.00', '\$40.00'],
                historicalColors: (
                  foreground: Colors.amber,
                  background: Colors.brown,
                ),
                monthlyColors: (
                  foreground: Colors.green,
                  background: Colors.black,
                ),
                labels: const [],
                showDetail: showDetail,
                onToggleDetail: () => setState(() => showDetail = !showDetail),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildSummary());
    expect(find.text('Ventas del mes'), findsOneWidget);
    expect(find.text('\$100.00'), findsWidgets);
    expect(find.text('Ocultar detalle'), findsOneWidget);
    expect(find.text('Histórico'), findsOneWidget);

    await tester.tap(find.text('Ocultar detalle'));
    await tester.pump();
    expect(find.text('Ventas del mes'), findsOneWidget);
    expect(find.text('\$100.00'), findsOneWidget);
    expect(find.text('Ver detalle'), findsOneWidget);
    expect(find.text('Histórico'), findsNothing);
    expect(find.text('Cobrado · 60%'), findsNothing);

    await tester.tap(find.text('Ver detalle'));
    await tester.pump();
    expect(find.text('Ocultar detalle'), findsOneWidget);
    expect(find.text('Histórico'), findsOneWidget);
    expect(find.text('Cobrado · 60%'), findsOneWidget);
  });
}
