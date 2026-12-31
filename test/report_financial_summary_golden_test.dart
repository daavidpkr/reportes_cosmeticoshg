import 'package:cosmeticos_hg_reportes/screens/reporte/report_summary_cards.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/theme/hg_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _summary(HgThemeColors colors, bool expanded) => MaterialApp(
      theme: ThemeData(
        brightness:
            colors == HgThemeColors.dark ? Brightness.dark : Brightness.light,
        extensions: [colors],
      ),
      home: Scaffold(
        backgroundColor: colors == HgThemeColors.dark
            ? const Color(0xFF171217)
            : const Color(0xFFF5F3F6),
        body: Padding(
          padding: const EdgeInsets.all(14),
          child: ReportMobileSummary(
            historicalAggregates: const ReportAggregates(
              historicalNailPolish: 18,
              historicalSales: 1200,
              totalReceivable: 340,
            ),
            monthlyValues: const ['\$1,000.00', '\$660.00', '\$340.00'],
            historicalColors: (
              foreground: Colors.white,
              background: Colors.black
            ),
            monthlyColors: (foreground: Colors.white, background: Colors.black),
            labels: const [],
            showDetail: expanded,
          ),
        ),
      ),
    );

void main() {
  testWidgets('golden de resumen financiero claro expandido y contraído',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 560));
    await tester.pumpWidget(_summary(HgThemeColors.light, true));
    await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
            'goldens/report_financial_summary_light_expanded.png'));
    await tester.pumpWidget(_summary(HgThemeColors.light, false));
    await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
            'goldens/report_financial_summary_light_collapsed.png'));
  });

  testWidgets('golden de resumen financiero oscuro expandido y contraído',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 560));
    await tester.pumpWidget(_summary(HgThemeColors.dark, true));
    await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
            'goldens/report_financial_summary_dark_expanded.png'));
    await tester.pumpWidget(_summary(HgThemeColors.dark, false));
    await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
            'goldens/report_financial_summary_dark_collapsed.png'));
  });
}
