import 'package:cosmeticos_hg_reportes/screens/reporte_screen.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_header.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_invoice_table.dart';
import 'package:cosmeticos_hg_reportes/services/reportes_store.dart';
import 'package:cosmeticos_hg_reportes/theme/hg_theme.dart';
import 'package:cosmeticos_hg_reportes/widgets/hg_menu_widgets.dart';
import 'package:cosmeticos_hg_reportes/widgets/hg_month_year_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el encabezado desktop comparte fila cuando hay ancho suficiente',
      (tester) async {
    final report = ReporteMensual(anio: 2026, mes: 2);

    Future<void> pumpAt(double width) async {
      await tester.binding.setSurfaceSize(Size(width, 300));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ReportDesktopHeader(
                layout: ReportResponsiveLayout.forWidth(width),
                reports: [report],
                activeReportId: report.id,
                invoiceCount: 0,
                showSummary: true,
                onCreateMonth: () {},
                onToggleSummary: (_) {},
                onImportInvoices: () {},
                onReportChanged: (_) {},
                onDownloadPdf: () {},
                onMonthlyReport: () {},
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
    }

    for (final width in [1440.0, 1600.0, 1920.0]) {
      await pumpAt(width);
      final header = find.byKey(const ValueKey('report-desktop-header-row'));
      expect(header, findsOneWidget);
      final title = tester.getRect(find.text('Reporte de ventas'));
      final controls = [
        tester.getRect(find.widgetWithText(TextButton, 'Ocultar resumen')),
        tester.getRect(find.byType(HgMonthYearSelector)),
        tester.getRect(find.widgetWithText(OutlinedButton, 'Nuevo mes')),
        tester
            .getRect(find.widgetWithText(OutlinedButton, 'Subir facturas (0)')),
        tester.getRect(find.widgetWithText(OutlinedButton, 'PDF')),
        tester.getRect(find.widgetWithText(FilledButton, 'Reporte mensual')),
      ];
      final headerRect = tester.getRect(header);
      expect(headerRect.height, lessThanOrEqualTo(56));
      for (final control in controls) {
        expect(control.center.dy, closeTo(title.center.dy, 2));
        expect(control.top, greaterThanOrEqualTo(headerRect.top));
        expect(control.bottom, lessThanOrEqualTo(headerRect.bottom));
      }
      for (var i = 1; i < controls.length; i++) {
        expect(controls[i].left, greaterThanOrEqualTo(controls[i - 1].right));
      }
      expect(tester.takeException(), isNull);
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
  });

  test('los seis resúmenes conservan textos, orden y tonos semánticos', () {
    expect(reportSummaryLabels, const [
      'Total de ventas',
      'Total por cobrar',
      'Total de esmaltes',
      'Total de ventas mensuales',
      'Total de cobros mensuales',
      'Cartera mensual por cobrar',
    ]);

    for (final colors in const [HgThemeColors.light, HgThemeColors.dark]) {
      final historical =
          reportSummaryColors(colors, ReportSummaryGroup.historical);
      final monthly = reportSummaryColors(colors, ReportSummaryGroup.monthly);
      expect(historical.foreground, colors.warning);
      expect(historical.background, colors.warningContainer);
      expect(monthly.foreground, colors.positive);
      expect(monthly.background, colors.positiveContainer);
    }
  });

  test('la referencia visible oculta solo ceros iniciales', () {
    expect(visibleTableReference('000000717'), '717');
    expect(visibleTableReference('000'), '0');
    expect(visibleTableReference('000ABC'), 'ABC');
    expect(visibleTableReference('ABC-001'), 'ABC-001');
    expect(visibleTableReference(''), '');
  });

  group('geometría responsive compartida de reportes', () {
    test('selecciona las tres densidades con tipografía propia', () {
      expect(
          ReportResponsiveLayout.forWidth(1024).density, ReportDensity.compact);
      expect(ReportResponsiveLayout.forWidth(1280).tableFontSize, 12.5);
      expect(
          ReportResponsiveLayout.forWidth(1366).density, ReportDensity.normal);
      expect(ReportResponsiveLayout.forWidth(1366).tableFontSize, 13.5);
      expect(ReportResponsiveLayout.forWidth(1600).density, ReportDensity.wide);
      expect(ReportResponsiveLayout.forWidth(1920).tableFontSize, 15);
    });

    test('la tabla ocupa el ancho útil y limita el scroll a 1024', () {
      for (final width in [1600.0, 1920.0]) {
        final layout = ReportResponsiveLayout.forWidth(width);
        expect(layout.table.tableWidth, layout.contentWidth);
        expect(layout.table.needsHorizontalScroll, isFalse);
      }
      for (final width in [1024.0]) {
        final narrow = ReportResponsiveLayout.forWidth(width);
        expect(narrow.table.tableWidth, 1060);
        expect(narrow.table.needsHorizontalScroll, isTrue);
      }
      for (final width in [1280.0, 1366.0]) {
        final wideEnough = ReportResponsiveLayout.forWidth(width);
        expect(wideEnough.table.tableWidth, wideEnough.contentWidth);
        expect(wideEnough.table.needsHorizontalScroll, isFalse);
      }
    });

    test('el sobrante amplio prioriza cliente, nombre y vendedor', () {
      final at1600 = ReportResponsiveLayout.forWidth(1600).table;
      final at1920 = ReportResponsiveLayout.forWidth(1920).table;
      expect(at1920.clientWidth, greaterThan(at1600.clientWidth));
      expect(at1920.businessNameWidth, greaterThan(at1600.businessNameWidth));
      expect(at1920.sellerWidth, greaterThan(at1600.sellerWidth));
      expect(at1920.clientWidth, greaterThan(at1920.sellerWidth));
      expect(at1920.businessNameWidth, greaterThan(at1920.sellerWidth));
    });

    test('la tabla distingue interacción sin duplicar geometría', () {
      expect(ReportTableMode.values,
          [ReportTableMode.editable, ReportTableMode.readOnly]);
    });
  });

  group('rectángulos del marco real', () {
    for (final size in const [
      Size(1024, 768),
      Size(1280, 720),
      Size(1366, 768),
      Size(1600, 900),
      Size(1920, 1080),
    ]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()} alinea bloques',
          (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final layout = ReportResponsiveLayout.forWidth(size.width);

        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: ReportDesktopFrame(
              layout: layout,
              header: const SizedBox(height: 48),
              kpis: const _MeasuredBlock(
                key: ValueKey('kpis'),
                height: 76,
              ),
              toolbar: const _MeasuredBlock(
                key: ValueKey('toolbar'),
                height: 58,
              ),
              table: const _MeasuredBlock(
                key: ValueKey('table'),
                height: 200,
              ),
            ),
          ),
        ));

        final kpis = tester.getRect(find.byKey(const ValueKey('kpis')));
        final toolbar = tester.getRect(find.byKey(const ValueKey('toolbar')));
        final table = tester.getRect(find.byKey(const ValueKey('table')));

        for (final rect in [kpis, toolbar, table]) {
          expect(rect.left, closeTo(layout.pagePadding, .01));
          expect(
            rect.right,
            closeTo(size.width - layout.pagePadding, .01),
          );
          expect(rect.width, closeTo(layout.contentWidth, .01));
        }
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('alineación interna editable y solo lectura', () {
    for (final size in const [
      Size(1024, 768),
      Size(1280, 720),
      Size(1366, 768),
      Size(1600, 900),
      Size(1920, 1080),
    ]) {
      testWidgets(
          '${size.width.toInt()}×${size.height.toInt()} no deja franja antes de NRO',
          (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final layout = ReportResponsiveLayout.forWidth(size.width);
        final editableController = ScrollController();
        final readOnlyController = ScrollController();
        addTearDown(editableController.dispose);
        addTearDown(readOnlyController.dispose);

        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.symmetric(horizontal: layout.pagePadding),
              child: Column(
                children: [
                  Expanded(
                    child: _TableGeometryProbe(
                      prefix: 'editable',
                      minimumWidth: layout.table.tableWidth,
                      controller: editableController,
                      editable: true,
                    ),
                  ),
                  Expanded(
                    child: _TableGeometryProbe(
                      prefix: 'readonly',
                      minimumWidth: layout.table.tableWidth,
                      controller: readOnlyController,
                      editable: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ));

        double leadingInset(String prefix) {
          final surface = tester.getRect(
            find.byKey(ValueKey('$prefix-surface')),
          );
          final nro = tester.getRect(find.byKey(ValueKey('$prefix-nro')));
          return nro.left - surface.left;
        }

        double trailingInset(String prefix) {
          final surface = tester.getRect(
            find.byKey(ValueKey('$prefix-surface')),
          );
          final saldo = tester.getRect(find.byKey(ValueKey('$prefix-saldo')));
          return surface.right - saldo.right;
        }

        final editableInset = leadingInset('editable');
        final readOnlyInset = leadingInset('readonly');
        expect(editableInset, lessThanOrEqualTo(32));
        expect(readOnlyInset, lessThanOrEqualTo(32));
        expect((editableInset - readOnlyInset).abs(), lessThanOrEqualTo(8));
        expect(trailingInset('editable'), lessThanOrEqualTo(32));
        expect(trailingInset('readonly'), lessThanOrEqualTo(32));
        expect(editableController.offset, 0);
        expect(readOnlyController.offset, 0);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('estilos de estado de la tabla', () {
    for (final theme in const [
      (Brightness.light, HgThemeColors.light),
      (Brightness.dark, HgThemeColors.dark),
    ]) {
      testWidgets(
        'centra referencias y no desborda en tema ${theme.$1.name}',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(1024, 768));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final layout = ReportResponsiveLayout.forWidth(1024);

          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(
              brightness: theme.$1,
              extensions: [theme.$2],
            ),
            home: Scaffold(
              body: ReportTableContentFrame(
                minimumWidth: layout.table.tableWidth,
                table: ReportInvoiceTable(
                  mode: ReportInvoiceTableMode.readOnly,
                  geometry: layout.table,
                  scale: layout.tableScale,
                  headingFontSize: layout.tableHeadingFontSize,
                  dataFontSize: layout.tableFontSize,
                  headerBuilder: (label, _) => Text(
                    label,
                    key: label == 'FACTURA'
                        ? const ValueKey('reference-heading')
                        : null,
                  ),
                  rows: [
                    _invoiceRow(
                      status: ReportInvoiceRowStatus.cancelled,
                      reference: '717',
                      referenceKey: const ValueKey('cancelled-reference'),
                    ),
                    _invoiceRow(
                      status: ReportInvoiceRowStatus.paid,
                      reference: '42',
                      referenceKey: const ValueKey('paid-reference'),
                    ),
                    _invoiceRow(
                      status: ReportInvoiceRowStatus.partialPayment,
                      reference: '18',
                      referenceKey: const ValueKey('partial-reference'),
                    ),
                  ],
                ),
              ),
            ),
          ));

          final dataTable = tester.widget<DataTable>(find.byType(DataTable));
          expect(dataTable.rows[0].color?.resolve({}), isNotNull);
          expect(dataTable.rows[1].color?.resolve({}), isNotNull);
          expect(dataTable.rows[2].color?.resolve({}), isNotNull);

          final heading = tester.getCenter(
            find.byKey(const ValueKey('reference-heading')),
          );
          for (final key in const [
            ValueKey('cancelled-reference'),
            ValueKey('paid-reference'),
            ValueKey('partial-reference'),
          ]) {
            expect(
                tester.getCenter(find.byKey(key)).dx, closeTo(heading.dx, 1));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}

ReportInvoiceRow _invoiceRow({
  required ReportInvoiceRowStatus status,
  required String reference,
  required Key referenceKey,
}) {
  final cells = List<DataCell>.generate(
    ReportInvoiceTable.columnLabels.length,
    (index) => DataCell(
      index == 1
          ? SizedBox(
              width: 72 * .78,
              child: Center(
                child: Text(
                  reference,
                  key: referenceKey,
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Text('$index'),
    ),
  );
  return ReportInvoiceRow(
    status: status,
    data: DataRow(cells: cells),
  );
}

class _MeasuredBlock extends StatelessWidget {
  const _MeasuredBlock({required super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: height,
      );
}

class _TableGeometryProbe extends StatelessWidget {
  const _TableGeometryProbe({
    required this.prefix,
    required this.minimumWidth,
    required this.controller,
    required this.editable,
  });

  final String prefix;
  final double minimumWidth;
  final ScrollController controller;
  final bool editable;

  @override
  Widget build(BuildContext context) => Container(
        key: ValueKey('$prefix-viewport'),
        child: ReportTableContentFrame(
          minimumWidth: minimumWidth,
          horizontalController: controller,
          footer: editable ? const SizedBox(width: 120, height: 32) : null,
          table: SizedBox(
            key: ValueKey('$prefix-surface'),
            width: minimumWidth - 180,
            height: 100,
            child: Stack(
              children: [
                Positioned(
                  left: 7,
                  child: Text('NRO', key: ValueKey('$prefix-nro')),
                ),
                Positioned(
                  right: 7,
                  child: Text('SALDO', key: ValueKey('$prefix-saldo')),
                ),
              ],
            ),
          ),
        ),
      );
}
