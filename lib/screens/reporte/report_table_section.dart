import 'package:flutter/material.dart';

import '../../theme/hg_theme.dart';
import 'report_invoice_table.dart';
import 'report_responsive_layout.dart';

class ReportTableSection extends StatelessWidget {
  const ReportTableSection({
    required this.geometry,
    required this.rows,
    required this.scale,
    required this.headingFontSize,
    required this.dataFontSize,
    required this.headerBuilder,
    required this.onDeleteReport,
    super.key,
  });

  final ReportTableGeometry geometry;
  final List<ReportInvoiceRow> rows;
  final double scale;
  final double headingFontSize;
  final double dataFontSize;
  final ReportInvoiceHeaderBuilder headerBuilder;
  final VoidCallback onDeleteReport;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('report-table-container'),
        decoration: BoxDecoration(
          color: context.hg.panel,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: ReportTableContentFrame(
          minimumWidth: geometry.tableWidth,
          table: ReportInvoiceTable(
            mode: ReportInvoiceTableMode.editable,
            geometry: geometry,
            scale: scale,
            headingFontSize: headingFontSize,
            dataFontSize: dataFontSize,
            headerBuilder: headerBuilder,
            rows: rows,
          ),
          footer: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 28, 12),
            child: FilledButton.icon(
              onPressed: onDeleteReport,
              style: FilledButton.styleFrom(
                  backgroundColor: context.hg.danger,
                  visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Eliminar reporte'),
            ),
          ),
        ),
      );
}
