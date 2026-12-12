import 'package:flutter/material.dart';

import '../../services/reportes_store.dart';
import '../../theme/hg_theme.dart';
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

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final title = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Reporte de ventas',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface)),
              const SizedBox(height: 4),
              Text('Registro mensual de facturas, abonos y saldos por cliente',
                  style:
                      TextStyle(fontSize: 12.5, color: context.hg.mutedText)),
            ],
          );
          final controls = Wrap(
            alignment: WrapAlignment.end,
            spacing: layout.compact ? 6 : 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onCreateMonth,
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: const Text('Nuevo mes'),
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Switch(value: showSummary, onChanged: onToggleSummary),
                Text(showSummary ? 'Ocultar resumen' : 'Mostrar resumen'),
              ]),
              OutlinedButton.icon(
                onPressed: onImportInvoices,
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                icon: const Icon(Icons.upload_file, size: 18),
                label: Text('Subir facturas ($invoiceCount)'),
              ),
              SizedBox(
                width: 190,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: activeReportId,
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.calendar_month, size: 19),
                      isDense: true),
                  items: reports
                      .map((report) => DropdownMenuItem(
                            value: report.id,
                            child: Text(report.nombre,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                          ))
                      .toList(),
                  onChanged: onReportChanged,
                ),
              ),
            ],
          );
          if (constraints.maxWidth >= 960) {
            return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 12),
                  controls,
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
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Reporte de ventas',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('Facturas, abonos y saldos por cliente',
              style: TextStyle(color: context.hg.mutedText, fontSize: 11)),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 298),
              child: Row(children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: activeReportId,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.calendar_month_outlined, size: 17),
                      prefixIconConstraints: BoxConstraints(minWidth: 34),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                      isDense: true,
                    ),
                    items: reports
                        .map((report) => DropdownMenuItem(
                            value: report.id, child: Text(report.nombre)))
                        .toList(),
                    onChanged: onReportChanged,
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: showSummary ? 'Ocultar resumen' : 'Mostrar resumen',
                  child: Switch(value: showSummary, onChanged: onToggleSummary),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: onCreateMonth,
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  child: const Tooltip(
                      message: 'Nuevo mes',
                      child: Icon(Icons.add_box_outlined, size: 19)),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: onImportInvoices,
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  child: const Tooltip(
                      message: 'Subir facturas',
                      child: Icon(Icons.upload_file, size: 19)),
                ),
              ]),
            ),
          ),
        ],
      );
}
