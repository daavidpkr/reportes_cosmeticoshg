import 'package:flutter/material.dart';

import '../../services/reportes_store.dart';
import '../../theme/hg_theme.dart';
import '../../widgets/hg_month_year_selector.dart';
import 'report_responsive_layout.dart';

class ReportDesktopHeader extends StatelessWidget {
  const ReportDesktopHeader({
    required this.layout,
    required this.reports,
    required this.activeReportId,
    required this.invoiceCount,
    required this.showSummary,
    required this.onCreateMonth,
    required this.onToggleSummary,
    required this.onImportInvoices,
    required this.onReportChanged,
    required this.onDownloadPdf,
    required this.onMonthlyReport,
    super.key,
  });

  final ReportResponsiveLayout layout;
  final List<ReporteMensual> reports;
  final String? activeReportId;
  final int invoiceCount;
  final bool showSummary;
  final VoidCallback onCreateMonth;
  final ValueChanged<bool> onToggleSummary;
  final VoidCallback onImportInvoices;
  final ValueChanged<String?> onReportChanged;
  final VoidCallback onDownloadPdf;
  final VoidCallback onMonthlyReport;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final years = reports.map((report) => report.anio).toSet().toList();
          final monthsByYear = <int, List<int>>{
            for (final year in years)
              year: reports
                  .where((report) => report.anio == year)
                  .map((report) => report.mes)
                  .toList(),
          };
          final activeParts = activeReportId?.split('-') ?? const <String>[];
          final selectedYear =
              activeParts.isEmpty ? null : int.tryParse(activeParts[0]);
          final selectedMonth =
              activeParts.length > 1 ? int.tryParse(activeParts[1]) : null;
          final title = Text('Reporte de ventas',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface));
          final buttonStyle = OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11)));
          final controlChildren = <Widget>[
            TextButton(
              onPressed: () => onToggleSummary(!showSummary),
              style: TextButton.styleFrom(
                foregroundColor: context.hg.plum,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: Text(showSummary ? 'Ocultar resumen' : 'Mostrar resumen'),
            ),
            SizedBox(
              width: constraints.maxWidth < 620 ? constraints.maxWidth : 360,
              child: HgMonthYearSelector(
                years: years,
                monthsByYear: monthsByYear,
                selectedYear: selectedYear,
                selectedMonth: selectedMonth,
                hierarchicalOnChanged: (year, month) => onReportChanged(
                    year == null || month == null
                        ? activeReportId
                        : '$year-${month.toString().padLeft(2, '0')}'),
                isExpanded: true,
                initialValue: activeReportId,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.calendar_month, size: 19),
                  isDense: true,
                ),
                items: reports
                    .map((report) => DropdownMenuItem(
                          value: report.id,
                          child: Text(report.nombre,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                        ))
                    .toList(),
                onChanged: onReportChanged,
              ),
            ),
            OutlinedButton.icon(
              onPressed: onCreateMonth,
              style: buttonStyle,
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: const Text('Nuevo mes'),
            ),
            OutlinedButton.icon(
              onPressed: onImportInvoices,
              style: buttonStyle,
              icon: const Icon(Icons.upload_file, size: 18),
              label: Text('Subir facturas ($invoiceCount)'),
            ),
            OutlinedButton.icon(
              onPressed: onDownloadPdf,
              style: buttonStyle,
              icon: const Icon(Icons.download, size: 18),
              label: const Text('PDF'),
            ),
            FilledButton.icon(
              onPressed: onMonthlyReport,
              style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11))),
              icon: const Icon(Icons.analytics_outlined, size: 18),
              label: const Text('Reporte mensual'),
            ),
          ];
          final controlSpacing = layout.compact ? 6.0 : 8.0;
          final controls = Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: controlSpacing,
            runSpacing: 8,
            children: controlChildren,
          );
          final wideControls = Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < controlChildren.length; i++) ...[
                if (i > 0) SizedBox(width: controlSpacing),
                controlChildren[i],
              ],
            ],
          );
          // The complete desktop header fits in one row from this width on.
          // Below it, keep the existing stacked fallback so the actions can
          // wrap without colliding with the title on smaller desktop windows.
          if (constraints.maxWidth >= 1100) {
            return Row(
                key: const ValueKey('report-desktop-header-row'),
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  title,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: wideControls,
                      ),
                    ),
                  ),
                ]);
          }
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: controls),
              ]);
        },
      );
}

class ReportMobileHeader extends StatelessWidget {
  const ReportMobileHeader({
    required this.reports,
    required this.activeReportId,
    required this.showSummary,
    required this.onReportChanged,
    required this.onToggleSummary,
    required this.onCreateMonth,
    required this.onImportInvoices,
    super.key,
  });

  final List<ReporteMensual> reports;
  final String? activeReportId;
  final bool showSummary;
  final ValueChanged<String?> onReportChanged;
  final ValueChanged<bool> onToggleSummary;
  final VoidCallback onCreateMonth;
  final VoidCallback onImportInvoices;

  @override
  Widget build(BuildContext context) {
    final colors = context.hg;
    final line = Theme.of(context).colorScheme.outlineVariant;
    final years = reports.map((report) => report.anio).toSet().toList();
    final monthsByYear = <int, List<int>>{
      for (final year in years)
        year: reports
            .where((report) => report.anio == year)
            .map((report) => report.mes)
            .toList(),
    };
    final activeParts = activeReportId?.split('-') ?? const <String>[];
    final selectedYear =
        activeParts.isEmpty ? null : int.tryParse(activeParts[0]);
    final selectedMonth =
        activeParts.length > 1 ? int.tryParse(activeParts[1]) : null;
    return Row(
      children: [
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              color: colors.input,
              border: Border.all(color: line),
              borderRadius: BorderRadius.circular(14),
            ),
            child: DropdownButtonHideUnderline(
              child: HgMonthYearSelector(
                years: years,
                monthsByYear: monthsByYear,
                selectedYear: selectedYear,
                selectedMonth: selectedMonth,
                hierarchicalOnChanged: (year, month) => onReportChanged(
                    year == null || month == null
                        ? activeReportId
                        : '$year-${month.toString().padLeft(2, '0')}'),
                value: activeReportId,
                isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down),
                dropdownColor: colors.panel,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600),
                items: reports
                    .map((report) => DropdownMenuItem(
                          value: report.id,
                          child: Row(children: [
                            Icon(Icons.calendar_month_outlined,
                                size: 20, color: colors.plum),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(report.nombre,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis)),
                          ]),
                        ))
                    .toList(),
                onChanged: onReportChanged,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _squareButton(
          context,
          icon: Icons.add,
          onPressed: onCreateMonth,
          background: colors.panel,
          tooltip: 'Nuevo mes',
        ),
        const SizedBox(width: 8),
        _squareButton(
          context,
          icon: Icons.file_upload_outlined,
          onPressed: onImportInvoices,
          background: colors.burgundy,
          foreground: Colors.white,
          tooltip: 'Subir facturas',
        ),
      ],
    );
  }

  Widget _squareButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onPressed,
    required Color background,
    required String tooltip,
    Color? foreground,
  }) =>
      SizedBox(
        width: 46,
        height: 46,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground ?? context.hg.plum,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            side:
                BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          icon: Icon(icon, size: 20),
        ),
      );
}
