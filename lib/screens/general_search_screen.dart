import 'dart:async';

import 'package:flutter/material.dart';

import '../models/invoice_status.dart';
import '../models/fila_venta.dart';
import '../services/supabase_reportes_service.dart';
import '../services/payment_mutation_bus.dart';
import '../theme/hg_theme.dart';
import 'reporte/report_invoice_table.dart';
import 'reporte/report_responsive_layout.dart';

typedef GlobalInvoiceSearch = Future<List<GlobalInvoiceRow>> Function(
  String query, {
  required int offset,
  required int limit,
});
typedef GlobalPaymentEditor = Future<bool> Function(
  GlobalInvoiceRow invoice,
  int index, {
  required bool isNew,
});
typedef GlobalAdditionalPayments = Future<void> Function(
    GlobalInvoiceRow invoice);
typedef GlobalPayInFull = Future<bool> Function(GlobalInvoiceRow invoice);
typedef GlobalInvoiceDetail = Future<void> Function(GlobalInvoiceRow invoice);
typedef GlobalCustomerProfile = Future<bool> Function(GlobalInvoiceRow invoice);
typedef GlobalReschedule = Future<void> Function(GlobalInvoiceRow invoice);

class GeneralSearchScreen extends StatefulWidget {
  const GeneralSearchScreen({
    required this.onEditPayment,
    required this.onManageAdditionalPayments,
    this.onPayInFull,
    this.onOpenDetail,
    this.onOpenCustomerProfile,
    this.onReschedule,
    this.search,
    this.useMobileCards,
    super.key,
  });

  final GlobalInvoiceSearch? search;
  final GlobalPaymentEditor onEditPayment;
  final GlobalAdditionalPayments onManageAdditionalPayments;
  final GlobalPayInFull? onPayInFull;
  final GlobalInvoiceDetail? onOpenDetail;
  final GlobalCustomerProfile? onOpenCustomerProfile;
  final GlobalReschedule? onReschedule;
  final bool? useMobileCards;

  @override
  State<GeneralSearchScreen> createState() => _GeneralSearchScreenState();
}

class _GeneralSearchScreenState extends State<GeneralSearchScreen> {
  static const pageSize = 50;
  final _controller = TextEditingController();
  SupabaseReportesService? _service;
  Timer? _debounce;
  int _generation = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  final _rows = <GlobalInvoiceRow>[];

  @override
  void initState() {
    super.initState();
    PaymentMutationBus.instance.addListener(_onConfirmedMutation);
  }

  void _onConfirmedMutation() {
    if (!mounted || _controller.text.trim().isEmpty || _loading) return;
    unawaited(_load(replace: true));
  }

  GlobalInvoiceSearch get _search =>
      widget.search ??
      (_service ??= SupabaseReportesService()).buscarFilasGlobales;

  @override
  void dispose() {
    PaymentMutationBus.instance.removeListener(_onConfirmedMutation);
    _generation++;
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _clearResults() {
    _debounce?.cancel();
    _generation++;
    setState(() {
      _rows.clear();
      _loading = false;
      _hasMore = true;
      _error = null;
    });
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _generation++;
    if (value.trim().isEmpty) {
      _clearResults();
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _load(replace: true),
    );
    setState(() {});
  }

  Future<void> _load({required bool replace}) async {
    if ((!replace && _loading) || (!replace && !_hasMore)) return;
    final query = _controller.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (query.isEmpty) {
      _clearResults();
      return;
    }
    final generation = replace ? ++_generation : _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final from = replace ? 0 : _rows.length;
      final terms = query
          .split(',')
          .map((term) => term.trim().replaceAll(RegExp(r'\s+'), ' '))
          .where((term) => term.isNotEmpty)
          .toList(growable: false);
      final pages = await Future.wait([
        for (final term in terms)
          _search(term, offset: replace ? 0 : from, limit: pageSize),
      ]);
      final unique = <String, GlobalInvoiceRow>{};
      for (final item in pages.expand((items) => items)) {
        unique['${item.reportMonth}\u0000${item.row.referencia}\u0000${item.row.numero}'] =
            item;
      }
      final page = unique.values.toList(growable: false);
      if (!mounted || generation != _generation) return;
      setState(() {
        if (replace) _rows.clear();
        _rows.addAll(page);
        _hasMore = pages.any((items) => items.length == pageSize);
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = 'No se pudo buscar facturas.';
        _loading = false;
      });
    } finally {
      // Successful requests clear loading together with the result update,
      // avoiding a second full-screen rebuild.
    }
  }

  Future<void> _editPayment(GlobalInvoiceRow invoice, int index) async {
    final changed = await widget.onEditPayment(invoice, index, isNew: false);
    if (changed && mounted) await _load(replace: true);
  }

  Future<void> _managePayments(GlobalInvoiceRow invoice) async {
    await widget.onManageAdditionalPayments(invoice);
    if (mounted) await _load(replace: true);
  }

  Widget _paymentButton(GlobalInvoiceRow invoice, int index, double scale) {
    final payment = invoice.row.abonos[index];
    return ReportPaymentButton(
      payment: payment,
      tooltip: invoice.row.anulada
          ? 'Factura anulada'
          : payment.valor == 0
              ? 'Añadir abono · ${invoice.reportMonth}'
              : 'Número de recibo: '
                  '${payment.numeroRecibo?.toString() ?? 'Sin número de recibo (registro histórico)'}\n'
                  'Comentario: ${payment.comentario.isEmpty ? 'Sin comentario' : payment.comentario}',
      buttonKey: ValueKey(
        'global-payment-${invoice.reportMonth}-${invoice.row.numero}-$index',
      ),
      fontSize: 14 * scale,
      onPressed:
          invoice.row.anulada ? null : () => _editPayment(invoice, index),
    );
  }

  Widget _additionalButton(GlobalInvoiceRow invoice, {double scale = 1}) {
    final row = invoice.row;
    return SizedBox(
      width: 42 * scale,
      height: ReportPaymentButton.touchHeight,
      child: IconButton.filledTonal(
        key: ValueKey('global-additional-${invoice.reportMonth}-${row.numero}'),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        tooltip: row.anulada
            ? 'Factura anulada'
            : row.abonos.length > 2
                ? 'Ver o añadir abonos (${row.abonos.length - 2})'
                : 'Añadir otro abono a esta fila',
        onPressed: row.anulada ? null : () => _managePayments(invoice),
        icon: Badge(
          isLabelVisible: row.abonos.length > 2,
          label: Text('${row.abonos.length - 2}'),
          child: Icon(Icons.add, size: 20 * scale),
        ),
      ),
    );
  }

  Widget _customerLink(
    GlobalInvoiceRow invoice,
    String value,
    double width,
    String field,
  ) {
    final enabled = invoice.row.customerId?.trim().isNotEmpty == true &&
        widget.onOpenCustomerProfile != null;
    return Semantics(
      button: enabled,
      label: enabled ? 'Abrir perfil por $field: $value' : value,
      child: Tooltip(
        message: enabled ? 'Abrir perfil del cliente' : value,
        child: InkWell(
          onTap: enabled ? () => widget.onOpenCustomerProfile!(invoice) : null,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 48, maxWidth: width),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fitText(String value, {TextStyle? style}) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(value, maxLines: 1, style: style),
      );

  // ignore: unused_element
  ReportInvoiceRow _row(BuildContext context, GlobalInvoiceRow invoice,
      ReportTableGeometry geometry, double scale) {
    final row = invoice.row;
    final status = invoiceStatus(row, scheduledDate: invoice.paymentDate);
    return ReportInvoiceRow(
      status: reportRowStatus(status),
      data: DataRow(
        key: ValueKey(
            'global-${invoice.reportMonth}-${row.numero}-${row.referencia}'),
        cells: [
          DataCell(SizedBox(
              width: 24 * scale,
              child: Text('${row.numero}', textAlign: TextAlign.center))),
          DataCell(
              Tooltip(
                message: 'Mes original: ${invoice.reportMonth}',
                child: SizedBox(
                  width: 72 * scale,
                  child: Center(
                    child: Text(
                      visibleTableReference(row.referencia),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              onTap: widget.onOpenDetail == null
                  ? null
                  : () => widget.onOpenDetail!(invoice)),
          DataCell(_customerLink(
              invoice, row.cliente, geometry.clientWidth, 'nombre')),
          DataCell(_customerLink(invoice, row.nombreComercial,
              geometry.businessNameWidth, 'nombre comercial')),
          DataCell(_fitText(row.fecha)),
          DataCell(_fitText(row.numeroFactura)),
          DataCell(ConstrainedBox(
            constraints: BoxConstraints(maxWidth: geometry.sellerWidth),
            child: Text(row.vendedorVisible, overflow: TextOverflow.ellipsis),
          )),
          DataCell(_fitText(row.esmalteVisible)),
          DataCell(_fitText(
              row.anulada ? 'ANULADA' : '\$${row.venta.toStringAsFixed(2)}')),
          DataCell(_paymentButton(invoice, 0, scale)),
          DataCell(_paymentButton(invoice, 1, scale)),
          DataCell(_additionalButton(invoice, scale: scale)),
          DataCell(_fitText(row.anulada
              ? 'ANULADA'
              : '\$${row.totalAbonos.toStringAsFixed(2)}')),
          DataCell(_fitText(
            row.anulada ? 'ANULADA' : '\$${row.saldo.toStringAsFixed(2)}',
            style: const TextStyle(fontWeight: FontWeight.bold),
          )),
        ],
      ),
    );
  }

  Widget _mobileCard(BuildContext context, GlobalInvoiceRow invoice) {
    final row = invoice.row;
    final realPayments =
        row.abonos.where(esAbonoCanonico).toList(growable: false);
    final emptyPaymentIndex =
        row.abonos.indexWhere((payment) => !esAbonoCanonico(payment));
    final newPaymentIndex =
        emptyPaymentIndex < 0 ? row.abonos.length : emptyPaymentIndex;
    final semanticStatus =
        invoiceStatus(row, scheduledDate: invoice.paymentDate);
    final status = invoiceDisplayStatus(row, semanticStatus).toUpperCase();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = context.hg;
    final statusColor = switch (semanticStatus) {
      InvoiceStatus.paid => const Color(0xFF00E676),
      InvoiceStatus.partial =>
        isDark ? const Color(0xFFFFFF00) : const Color(0xFFFFC400),
      InvoiceStatus.overdue => const Color(0xFF00B7FF),
      InvoiceStatus.cancelled => const Color(0xFFFF1744),
      InvoiceStatus.pending => const Color(0xFF81747F),
    };
    final cardColor = switch (semanticStatus) {
      InvoiceStatus.paid =>
        isDark ? const Color(0xFF2F3F34) : colors.positiveContainer,
      InvoiceStatus.partial =>
        (isDark ? HgThemeColors.dark.warning : colors.warning)
            .withValues(alpha: isDark ? .28 : .24),
      InvoiceStatus.overdue =>
        isDark ? const Color(0xFF173142) : const Color(0xFFE4F2FA),
      InvoiceStatus.cancelled =>
        isDark ? const Color(0xFF4B2632) : const Color(0xFFFBE7EC),
      InvoiceStatus.pending => isDark ? const Color(0xFF251C26) : colors.panel,
    };
    return Card(
      key: ValueKey(
          'global-card-${invoice.reportMonth}-${row.numero}-${row.referencia}'),
      margin: const EdgeInsets.only(bottom: 9),
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: statusColor, width: 1.4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                    color: context.hg.tableHeader,
                    borderRadius: BorderRadius.circular(9)),
                child: Text('Nro ${row.numero}',
                    style: TextStyle(
                        color: context.hg.plum,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700))),
            const SizedBox(width: 9),
            Expanded(
                child: InkWell(
              onTap: widget.onOpenDetail == null
                  ? null
                  : () => widget.onOpenDetail!(invoice),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.cliente,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700)),
                    if (row.nombreComercial.trim().isNotEmpty)
                      Text(row.nombreComercial,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: context.hg.mutedText, fontSize: 11.5)),
                  ]),
            )),
            const SizedBox(width: 8),
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(99)),
                child: Text(status,
                    style: TextStyle(
                        color: isDark ? const Color(0xFF171217) : colors.panel,
                        fontSize: 11,
                        fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, constraints) {
            final fields = [
              _searchField('Factura', row.numeroFactura),
              _searchField(
                'Referencia',
                'Ref. ${visibleTableReference(row.referencia)}',
                onTap: widget.onOpenDetail == null
                    ? null
                    : () => widget.onOpenDetail!(invoice),
              ),
              _searchField('Fecha', _formatInvoiceDate(row.fecha)),
              _searchField('Vendedor', row.vendedorVisible),
              _searchField('Esmaltes', row.esmalteVisible),
            ];
            if (constraints.maxWidth < 620) {
              return Wrap(spacing: 12, runSpacing: 7, children: fields);
            }
            return Row(
                children: fields
                    .map((field) => Expanded(child: field))
                    .toList(growable: false));
          }),
          Divider(height: 18, color: Theme.of(context).colorScheme.outline),
          Row(children: [
            _searchMoney('Venta', row.anulada ? 'ANULADA' : _money(row.venta)),
            _searchMoney('Total abonado',
                row.anulada ? 'ANULADA' : _money(row.totalAbonos)),
            _searchMoney('Saldo', row.anulada ? 'ANULADA' : _money(row.saldo),
                emphasized: true, positive: row.saldo <= .005),
          ]),
          if (widget.onReschedule != null && !row.anulada && !row.pagada)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: ValueKey(
                    'global-reschedule-${invoice.reportMonth}-${row.numero}'),
                onPressed: () => widget.onReschedule!(invoice),
                icon: const Icon(Icons.event_repeat_outlined, size: 17),
                label: Text(invoice.paymentDate == null
                    ? 'Programar cobro'
                    : 'Cobro: ${_formatPaymentDate(invoice.paymentDate!)}'),
              ),
            ),
          const SizedBox(height: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
                realPayments.isEmpty
                    ? 'Sin abonos todavía'
                    : realPayments
                        .asMap()
                        .entries
                        .map((entry) =>
                            'Abono ${row.abonos.indexOf(entry.value) + 1} · ${_money(entry.value.valor)}'
                            '${entry.value.fecha == null ? '' : ' · ${_formatPaymentDate(entry.value.fecha!)}'}')
                        .join('  '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: colors.mutedText, fontSize: 11)),
            if (row.saldo > .005 || widget.onPayInFull != null)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (row.saldo > .005)
                      FilledButton.icon(
                        key: ValueKey(
                            'global-add-payment-${invoice.reportMonth}-${row.numero}'),
                        onPressed: row.anulada
                            ? null
                            : () => widget.onEditPayment(
                                invoice, newPaymentIndex,
                                isNew: true),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Añadir abono'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          backgroundColor: const Color(0xFF7A1F3D),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    if (widget.onPayInFull != null)
                      OutlinedButton.icon(
                        key: ValueKey(
                            'global-pay-in-full-${invoice.reportMonth}-${row.numero}'),
                        onPressed: row.anulada
                            ? null
                            : () => widget.onPayInFull!(invoice),
                        icon: const Icon(Icons.done_all, size: 16),
                        label: const Text('Pagar total'),
                      ),
                  ],
                ),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _searchField(String label, String value, {VoidCallback? onTap}) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(color: context.hg.mutedText, fontSize: 10.5)),
        Text(value,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface, fontSize: 12)),
      ],
    );
    return SizedBox(
      width: 145,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }

  Widget _searchMoney(String label, String value,
          {bool emphasized = false, bool positive = false}) =>
      Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 13),
          decoration: BoxDecoration(
            color: context.hg.panel,
            borderRadius: BorderRadius.circular(13),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(color: context.hg.mutedText, fontSize: 11.5)),
            Text(value,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                    color: emphasized
                        ? positive
                            ? context.hg.positive
                            : context.hg.gold
                        : Theme.of(context).colorScheme.onSurface,
                    fontSize: emphasized ? 20 : 16,
                    fontWeight: FontWeight.w700)),
          ]),
        ),
      );

  String _formatPaymentDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

  String _formatInvoiceDate(String value) {
    final date = DateTime.tryParse(value);
    return date == null ? value : _formatPaymentDate(date);
  }

  String _money(double value) =>
      '\$${value.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]},')}';

  Widget? get _footer => _hasMore || _error != null
      ? Padding(
          padding: const EdgeInsets.all(12),
          child: TextButton.icon(
            onPressed: _loading ? null : () => _load(replace: false),
            icon: _loading
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.expand_more),
            label: Text(_error == null ? 'Cargar más' : 'Reintentar'),
          ),
        )
      : null;

  Widget _results(BuildContext context, ReportResponsiveLayout layout,
      ReportTableGeometry geometry) {
    return ListView(
      key: const ValueKey('global-search-cards'),
      padding: const EdgeInsets.only(bottom: 18),
      children: [
        ..._rows.map((invoice) => _mobileCard(context, invoice)),
        if (_footer case final footer?) footer,
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final layout = ReportResponsiveLayout.forWidth(constraints.maxWidth);
          final geometry = layout.table;
          final contentWidth =
              constraints.maxWidth <= 700 ? constraints.maxWidth : 980.0;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: contentWidth),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    constraints.maxWidth <= 700 ? 12 : 20,
                    26,
                    constraints.maxWidth <= 700 ? 12 : 20,
                    0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Búsqueda general',
                          style: TextStyle(
                              fontSize: 21, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 3),
                      Text('Busca una factura y registra sus abonos.',
                          style: TextStyle(
                              color: context.hg.mutedText, fontSize: 13)),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('global-search-field'),
                        controller: _controller,
                        onChanged: _onChanged,
                        decoration: InputDecoration(
                          hintText: 'Factura, cliente o nombre comercial',
                          prefixIcon: const Icon(Icons.search, size: 21),
                          hintStyle: const TextStyle(
                              color: Color(0xFFBBAFBA), fontSize: 14),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          filled: true,
                          fillColor: context.hg.input,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant)),
                          enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant)),
                          focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: context.hg.plum)),
                          suffixIcon: _controller.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _controller.clear();
                                    _clearResults();
                                  },
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_loading && _rows.isEmpty)
                        const Expanded(
                            child: Center(child: CircularProgressIndicator()))
                      else if (_error != null && _rows.isEmpty)
                        Expanded(
                          child: Center(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(_error!),
                                  const SizedBox(height: 8),
                                  FilledButton.tonal(
                                    onPressed: () => _load(replace: true),
                                    child: const Text('Reintentar'),
                                  ),
                                ]),
                          ),
                        )
                      else if (_rows.isEmpty)
                        Expanded(
                          child: Center(
                            child: Text(_controller.text.trim().isEmpty
                                ? 'Escribe para buscar una factura'
                                : 'No existen resultados.'),
                          ),
                        )
                      else
                        Expanded(child: _results(context, layout, geometry)),
                    ]),
              ),
            ),
          );
        },
      );
}
