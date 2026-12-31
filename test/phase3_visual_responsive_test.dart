import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/screens/payment_calendar/widgets/calendar_header.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_header.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte_screen.dart';
import 'package:cosmeticos_hg_reportes/services/reportes_store.dart';
import 'package:cosmeticos_hg_reportes/theme/hg_theme.dart';
import 'package:cosmeticos_hg_reportes/widgets/hg_menu_widgets.dart';
import 'package:cosmeticos_hg_reportes/widgets/hg_month_year_selector.dart';

void main() {
  final sizes = <double>[320, 360, 375, 390, 412, 430, 480, 600, 768];
  final scales = <double>[1, 1.15, 1.3, 1.5, 2];

  testWidgets('componentes compartidos soportan anchos y escalas de texto',
      (tester) async {
    final report = ReporteMensual(anio: 2026, mes: 12);
    for (final width in sizes) {
      for (final scale in scales) {
        await tester.binding.setSurfaceSize(Size(width, 260));
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light(useMaterial3: true).copyWith(
              extensions: const [HgThemeColors.light],
            ),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 260),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(8),
                  children: [
                    CalendarHeader(
                      monthLabel: 'Diciembre 2026',
                      onPrevious: () {},
                      onNext: () {},
                      onToday: () {},
                      onRefresh: () {},
                    ),
                    SizedBox(
                      height: 54,
                      child: HgMonthYearSelector(
                        years: const [2026, 2025],
                        monthsByYear: const {
                          2026: [12, 11, 10],
                          2025: [12],
                        },
                        selectedYear: 2026,
                        selectedMonth: 12,
                        hierarchicalOnChanged: (_, __) {},
                      ),
                    ),
                    HgSelectField<String>(
                      items: const [
                        DropdownMenuItem(
                          value: 'long',
                          child: Text('Vendedor con nombre extenso'),
                        ),
                      ],
                      initialValue: 'long',
                      onChanged: (_) {},
                    ),
                    ReportDesktopHeader(
                      layout: ReportResponsiveLayout.forWidth(width),
                      reports: [report],
                      activeReportId: report.id,
                      invoiceCount: 12,
                      showSummary: true,
                      onCreateMonth: () {},
                      onToggleSummary: (_) {},
                      onImportInvoices: () {},
                      onReportChanged: (_) {},
                      onDownloadPdf: () {},
                      onMonthlyReport: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull,
            reason: 'width=$width textScale=$scale');
      }
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  testWidgets('menú anclado permanece dentro de una ventana estrecha',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 300));
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(useMaterial3: true).copyWith(
          extensions: const [HgThemeColors.light],
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerRight,
            child: HgActionMenuButton<String>(
              tooltip: 'Abrir menú',
              constraints: const BoxConstraints(maxWidth: 600),
              itemBuilder: (_) => [
                const PopupMenuItem(
                    value: 'one', child: Text('Opción extensa')),
                const PopupMenuItem(
                    value: 'two', child: Text('Segunda opción')),
              ],
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Abrir menú'));
    await tester.pumpAndSettle();
    expect(find.text('Opción extensa'), findsOneWidget);
    final optionRect = tester.getRect(find.text('Opción extensa'));
    expect(optionRect.left, greaterThanOrEqualTo(0));
    expect(optionRect.top, greaterThanOrEqualTo(0));
    expect(optionRect.right, lessThanOrEqualTo(320));
    expect(optionRect.bottom, lessThanOrEqualTo(300));
    expect(tester.takeException(), isNull);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  testWidgets('menú real del logo permanece visible en ambos extremos',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    for (final alignment in [Alignment.centerLeft, Alignment.centerRight]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(useMaterial3: true).copyWith(
            extensions: const [HgThemeColors.light],
          ),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 600)),
            child: Scaffold(
              body: Align(
                alignment: alignment,
                child: ReportLogoMenu(
                  destination: ReportDestination.sellers,
                  onSelected: (_) {},
                  onVerifyInvoices: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('report-logo-menu')));
      await tester.pumpAndSettle();
      final overlaySizes = find
          .byType(Overlay)
          .evaluate()
          .map((element) => element.renderObject)
          .whereType<RenderBox>()
          .map((renderObject) => renderObject.size)
          .toList();
      final bounds = Size(
        overlaySizes.map((size) => size.width).reduce((a, b) => a > b ? a : b),
        overlaySizes.map((size) => size.height).reduce((a, b) => a > b ? a : b),
      );
      for (final label in [
        'Vendedores',
        'Verificar facturas',
        'Estadísticas',
        'Logs y diagnóstico',
      ]) {
        final rect = tester.getRect(find.text(label));
        expect(rect.left, greaterThanOrEqualTo(0), reason: label);
        expect(rect.top, greaterThanOrEqualTo(0), reason: label);
        expect(rect.right, lessThanOrEqualTo(bounds.width), reason: label);
        expect(rect.bottom, lessThanOrEqualTo(bounds.height), reason: label);
      }
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });
}
