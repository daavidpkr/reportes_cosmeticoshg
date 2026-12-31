import 'package:flutter/material.dart';

import '../../models/fila_venta.dart';
import '../../models/invoice_status.dart';
import '../../theme/hg_theme.dart';
import 'report_responsive_layout.dart';

enum ReportInvoiceTableMode { editable, readOnly, globalSearch }

enum ReportInvoiceRowStatus { normal, cancelled, paid, partialPayment, overdue }

ReportInvoiceRowStatus reportRowStatus(InvoiceStatus status) =>
    switch (status) {
      InvoiceStatus.cancelled => ReportInvoiceRowStatus.cancelled,
      InvoiceStatus.paid => ReportInvoiceRowStatus.paid,
      InvoiceStatus.overdue => ReportInvoiceRowStatus.overdue,
      InvoiceStatus.partial => ReportInvoiceRowStatus.partialPayment,
      InvoiceStatus.pending => ReportInvoiceRowStatus.normal,
    };

Color? reportInvoiceRowBackground(
  BuildContext context,
  ReportInvoiceRowStatus status,
) {
  final theme = Theme.of(context);
  final colors = theme.extension<HgThemeColors>() ??
      (theme.brightness == Brightness.dark
          ? HgThemeColors.dark
          : HgThemeColors.light);
  return switch (status) {
    ReportInvoiceRowStatus.cancelled => colors.cancelledBackground,
    ReportInvoiceRowStatus.paid => colors.paidBackground,
    ReportInvoiceRowStatus.partialPayment => colors.partialBackground,
    ReportInvoiceRowStatus.overdue => colors.overdueBackground,
    ReportInvoiceRowStatus.normal => null,
  };
}

Color reportInvoiceRowBorder(
  BuildContext context,
  ReportInvoiceRowStatus status,
) {
  final colors = context.hg;
  return switch (status) {
    ReportInvoiceRowStatus.cancelled => colors.cancelledBorder,
    ReportInvoiceRowStatus.paid => colors.paidBorder,
    ReportInvoiceRowStatus.partialPayment => colors.partialBorder,
    ReportInvoiceRowStatus.overdue => colors.overdueBorder,
    ReportInvoiceRowStatus.normal => Colors.transparent,
  };
}

Color reportInvoiceRowBorderForBrightness(
  Brightness brightness,
  ReportInvoiceRowStatus status,
) =>
    switch (status) {
      ReportInvoiceRowStatus.cancelled => brightness == Brightness.dark
          ? const Color(0xFFE17A91)
          : const Color(0xFF9A2945),
      ReportInvoiceRowStatus.paid => brightness == Brightness.dark
          ? const Color(0xFF72B88A)
          : const Color(0xFF28613E),
      ReportInvoiceRowStatus.partialPayment => brightness == Brightness.dark
          ? const Color(0xFFFFFF00)
          : const Color(0xFFFFC400),
      ReportInvoiceRowStatus.overdue => brightness == Brightness.dark
          ? const Color(0xFF00B7FF)
          : const Color(0xFF126B95),
      ReportInvoiceRowStatus.normal => Colors.transparent,
    };

@immutable
class ReportInvoiceRow {
  const ReportInvoiceRow({
    required this.data,
    required this.status,
    this.customRowBuilder,
  }) : dataBuilder = null;

  const ReportInvoiceRow.lazy({
    required this.status,
    required this.dataBuilder,
    this.customRowBuilder,
  }) : data = const DataRow(cells: <DataCell>[]);

  // Kept non-null for compatibility with read-only consumers and tests. Lazy
  // rows use this only as a placeholder; buildData creates the real row when
  // a DataTable actually needs it.
  final DataRow data;
  final DataRow Function(BuildContext context)? dataBuilder;
  final ReportInvoiceRowStatus status;
  final Widget Function(BuildContext context)? customRowBuilder;

  DataRow buildData(BuildContext context) => dataBuilder?.call(context) ?? data;
}

typedef ReportInvoiceHeaderBuilder = Widget Function(
  String label,
  String? filterKey,
);

/// Formats a reference for table cells without changing its stored value.
String visibleTableReference(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '';
  final visible = trimmed.replaceFirst(RegExp(r'^0+'), '');
  return visible.isEmpty ? '0' : visible;
}

class ReportPaymentButton extends StatelessWidget {
  const ReportPaymentButton({
    required this.payment,
    required this.tooltip,
    required this.onPressed,
    required this.fontSize,
    this.buttonKey,
    super.key,
  });

  static const double width = 92;
  static const double visualHeight = 40;
  static const double touchHeight = 48;

  final Abono payment;
  final String tooltip;
  final VoidCallback? onPressed;
  final double fontSize;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.hg;
    final hasPayment = payment.valor != 0 ||
        payment.numeroRecibo != null ||
        payment.comentario.trim().isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final emptyBackground = Color.alphaBlend(
      scheme.surfaceContainerHighest.withValues(alpha: .55),
      scheme.surface,
    );
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: width,
        height: touchHeight,
        child: Center(
          child: OutlinedButton(
            key: buttonKey,
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(
                Size(width, visualHeight),
              ),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 9, vertical: 8),
              ),
              side: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return BorderSide(color: colors.disabledText, width: 1.2);
                }
                return BorderSide(
                  color: hasPayment ? colors.positive : scheme.outline,
                  width: hasPayment ? 1.6 : 1.2,
                );
              }),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return scheme.surfaceContainerHighest;
                }
                if (states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)) {
                  return scheme.primary.withValues(alpha: .12);
                }
                return hasPayment ? colors.positiveContainer : emptyBackground;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.disabled)) {
                  return colors.disabledText;
                }
                return hasPayment ? colors.positive : scheme.onSurface;
              }),
              overlayColor: WidgetStatePropertyAll(
                scheme.primary.withValues(alpha: .12),
              ),
              mouseCursor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.disabled)
                      ? SystemMouseCursors.basic
                      : SystemMouseCursors.click),
              textStyle: WidgetStatePropertyAll(
                TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
              ),
            ),
            onPressed: onPressed,
            child: Text(
              payment.valor == 0
                  ? 'Añadir'
                  : '\$${payment.valor.toStringAsFixed(2)}',
            ),
          ),
        ),
      ),
    );
  }
}

/// Canonical table used by monthly sales and global invoice search. Row
/// behavior is supplied by each screen, while geometry, columns and visual
/// formatting remain identical.
class ReportInvoiceTable extends StatelessWidget {
  const ReportInvoiceTable({
    required this.mode,
    required this.geometry,
    required this.scale,
    required this.headingFontSize,
    required this.dataFontSize,
    required this.rows,
    required this.headerBuilder,
    this.footer,
    super.key,
  });

  static const columnLabels = <String>[
    'NRO',
    'FACTURA',
    'CLIENTE',
    'NOMBRE COMERCIAL',
    'FECHA',
    'VENDEDOR',
    'ESMALTE',
    'VENTA',
    'ABONOS',
    'TOT. ABONO',
    'SALDO',
  ];

  final ReportInvoiceTableMode mode;
  final ReportTableGeometry geometry;
  final double scale;
  final double headingFontSize;
  final double dataFontSize;
  final List<ReportInvoiceRow> rows;
  final ReportInvoiceHeaderBuilder headerBuilder;
  final Widget? footer;

  bool get usesCustomRows => rows.any((row) => row.customRowBuilder != null);

  static const double _headingRowHeight = 48;
  static const double _dataRowHeight = 62;

  Widget _header(
    String label,
    String? filterKey,
    double width, {
    Alignment alignment = Alignment.centerLeft,
  }) =>
      SizedBox(width: width, child: headerBuilder(label, filterKey));

  DataRow _styledRow(BuildContext context, ReportInvoiceRow item) {
    final row = item.buildData(context);
    final background = reportInvoiceRowBackground(context, item.status);
    return DataRow(
      key: row.key,
      selected: row.selected,
      onSelectChanged: row.onSelectChanged,
      onLongPress: row.onLongPress,
      onHover: row.onHover,
      color:
          background == null ? row.color : WidgetStatePropertyAll(background),
      mouseCursor: row.mouseCursor,
      cells: row.cells,
    );
  }

  @override
  Widget build(BuildContext context) => usesCustomRows
      ? _buildCustom(context)
      : CustomPaint(
          foregroundPainter: _ReportRowBorderPainter(
            statuses: rows.map((row) => row.status).toList(growable: false),
            brightness: Theme.of(context).brightness,
          ),
          child: DataTable(
            key: ValueKey('report-data-table-${mode.name}'),
            horizontalMargin: 7 * scale,
            columnSpacing: 10 * scale,
            dataRowMinHeight: _dataRowHeight,
            dataRowMaxHeight: _dataRowHeight,
            headingRowHeight: _headingRowHeight,
            headingRowColor: WidgetStatePropertyAll(context.hg.tableHeader),
            headingTextStyle: TextStyle(
              color: context.hg.mutedText,
              fontWeight: FontWeight.w600,
              letterSpacing: .7,
              fontSize: headingFontSize,
            ),
            dataTextStyle: TextStyle(fontSize: dataFontSize),
            columns: [
              DataColumn(label: _header(columnLabels[0], null, 24 * scale)),
              DataColumn(
                label: _header(
                  columnLabels[1],
                  'referencia',
                  72 * scale,
                  alignment: Alignment.center,
                ),
              ),
              DataColumn(
                  label: _header(
                      columnLabels[2], 'cliente', geometry.clientWidth)),
              DataColumn(
                  label: _header(
                      columnLabels[3], 'nombre', geometry.businessNameWidth)),
              DataColumn(label: _header(columnLabels[4], 'fecha', 72 * scale)),
              DataColumn(
                  label: _header(
                      columnLabels[5], 'vendedor', geometry.sellerWidth)),
              DataColumn(label: _header(columnLabels[6], null, 58 * scale)),
              DataColumn(label: _header(columnLabels[7], 'venta', 64 * scale)),
              DataColumn(
                  label: _header(
                      columnLabels[8], null, ReportPaymentButton.width * 2)),
              DataColumn(label: _header(columnLabels[9], null, 78 * scale)),
              DataColumn(label: _header(columnLabels[10], 'saldo', 68 * scale)),
            ],
            rows: rows.map((row) => _styledRow(context, row)).toList(),
          ),
        );

  /// Proporciones compartidas por el encabezado y las filas de escritorio.
  static const customColumnFlex = <int>[
    38, // NRO
    82, // FACTURA
    250, // CLIENTE
    190, // NOMBRE COMERCIAL
    112, // FECHA
    125, // VENDEDOR
    60, // ESMALTE
    85, // VENTA
    110, // ABONOS
    90, // TOT. ABONO
    90, // SALDO
  ];

  Widget _buildCustom(BuildContext context) {
    const labels = [
      'Nro.',
      'Factura',
      'Cliente',
      'Nombre comercial',
      'Fecha',
      'Vendedor',
      'Esmalte',
      'Venta',
      'Abonos',
      'Tot. abono',
      'Saldo'
    ];
    Widget cell(Widget child, int index, {bool right = false}) => Expanded(
          flex: customColumnFlex[index],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: right ? Alignment.centerRight : Alignment.centerLeft,
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: context.hg.mutedText,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                child: child,
              ),
            ),
          ),
        );
    final header = Container(
      height: 46,
      color: context.hg.tableHeader,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      child: Row(children: [
        for (var index = 0; index < labels.length; index++)
          cell(
            headerBuilder(
              labels[index],
              const [
                'nro',
                'referencia',
                'cliente',
                'nombre',
                'fecha',
                null,
                null,
                'venta',
                null,
                null,
                'saldo'
              ][index],
            ),
            index,
            right: index == 7 || index >= 9,
          ),
      ]),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            itemCount: rows.length + (footer == null ? 0 : 1),
            separatorBuilder: (_, __) => const SizedBox(height: 4),
            itemBuilder: (context, index) {
              if (index == rows.length) return footer!;
              final row = rows[index];
              final custom = row.customRowBuilder;
              return custom == null ? const SizedBox.shrink() : custom(context);
            },
          ),
        ),
      ],
    );
  }
}

class _ReportRowBorderPainter extends CustomPainter {
  const _ReportRowBorderPainter({
    required this.statuses,
    required this.brightness,
  });

  final List<ReportInvoiceRowStatus> statuses;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 1.4;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    for (final (index, status) in statuses.indexed) {
      paint.color = reportInvoiceRowBorderForBrightness(brightness, status);
      if (status == ReportInvoiceRowStatus.normal) continue;

      final top = ReportInvoiceTable._headingRowHeight +
          index * ReportInvoiceTable._dataRowHeight;
      final rect = Rect.fromLTWH(
        strokeWidth / 2,
        top + strokeWidth / 2,
        size.width - strokeWidth,
        ReportInvoiceTable._dataRowHeight - strokeWidth,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(5)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ReportRowBorderPainter oldDelegate) =>
      oldDelegate.brightness != brightness ||
      oldDelegate.statuses.length != statuses.length ||
      !oldDelegate.statuses.indexed.every(
        (item) => item.$2 == statuses[item.$1],
      );
}
