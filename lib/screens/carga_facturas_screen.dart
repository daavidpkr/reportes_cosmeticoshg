import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../services/facturas_store.dart';
import '../models/factura.dart';
import '../models/fila_venta.dart';
import '../services/invoice_batch_importer.dart';
import '../services/invoice_file_preparer.dart';
import '../services/diagnostic_logger.dart';
import '../services/payment_calendar_refresh.dart';
import '../services/supabase_reportes_service.dart';
import '../services/vendedores_store.dart';
import '../theme/hg_theme.dart';
import '../widgets/payment_editor_dialog.dart';
import '../widgets/invoice_cancellation_dialog.dart';
import '../widgets/hg_alert_dialog.dart';
import '../widgets/hg_menu_widgets.dart';

const _maxPaymentTermDays = 3650;
const _vendedorAnulacion = 'ANULADA';

class CargaFacturasScreen extends StatefulWidget {
  const CargaFacturasScreen({super.key, required this.mes, required this.anio});
  final int mes;
  final int anio;
  @override
  State<CargaFacturasScreen> createState() => _CargaFacturasScreenState();
}

class _UploadChip extends StatelessWidget {
  const _UploadChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 11),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xff493a49)),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(label,
            style: const TextStyle(color: Color(0xffbbafba), fontSize: 12)),
      );
}

class InvoiceIssuesDialog extends StatelessWidget {
  const InvoiceIssuesDialog({super.key, required this.review});
  final InvoiceBatchReview review;

  @override
  Widget build(BuildContext context) => HgAlertDialog(
        title: const Text('No hay facturas para importar'),
        content: SizedBox(
          width: 560,
          child: ListView(
            shrinkWrap: true,
            children: [
              ...review.fileIssues.map((e) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.warning_amber),
                  title: Text(e.fileName),
                  subtitle: Text(e.message))),
              ...review.issues.map((e) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.info_outline),
                  title: Text(e.fileName),
                  subtitle: Text(e.message))),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'))
        ],
      );
}

class InvoiceReviewDialog extends StatefulWidget {
  const InvoiceReviewDialog({
    super.key,
    required this.review,
    required this.vendedores,
    this.requirePaymentTerms = false,
  });
  final InvoiceBatchReview review;
  final List<Vendedor> vendedores;

  /// Kept opt-in for embedders that only exercise seller review.
  final bool requirePaymentTerms;

  @override
  State<InvoiceReviewDialog> createState() => _InvoiceReviewDialogState();
}

class _InvoiceReviewDialogState extends State<InvoiceReviewDialog> {
  bool _guardando = false;
  String? _masivo;
  String? _plazoMasivo;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _normalizarVendedores();
    if (!widget.requirePaymentTerms) {
      for (final invoice in widget.review.invoices) {
        invoice.termEstablished = true;
      }
    }
  }

  void _normalizarVendedores() {
    for (final invoice in widget.review.invoices) {
      final raw = invoice.vendedor;
      if (raw == null || raw.trim().isEmpty) continue;
      if (esVendedorAnulado(raw)) {
        invoice.vendedor = null;
        continue;
      }
      invoice.vendedor = canonicalSellerCode(raw, widget.vendedores);
    }
  }

  bool _esSinVendedor(ReviewableInvoice item) =>
      item.cancellation == null && (item.vendedor?.trim().isEmpty ?? true);

  bool _esContado(ReviewableInvoice item) => item.paymentTermDays == 0;

  bool _esCredito(ReviewableInvoice item) => (item.paymentTermDays ?? 0) > 0;

  List<ReviewableInvoice> _facturasDeTab(int tab) => widget.review.invoices
      .where((item) => switch (tab) {
            0 => item.paymentTermDays == null,
            1 => _esContado(item),
            _ => _esCredito(item),
          })
      .toList();

  int _tabDisponible() {
    if (_facturasDeTab(_selectedTab).isNotEmpty) return _selectedTab;
    for (var index = 0; index < 3; index++) {
      if (_facturasDeTab(index).isNotEmpty) return index;
    }
    return 0;
  }

  int get _asignadas => widget.review.invoices
      .where((item) =>
          (item.vendedor?.isNotEmpty ?? false) || item.cancellation != null)
      .length;
  int get _faltanVendedores =>
      widget.review.invoices.where(_esSinVendedor).length;
  bool get _plazosListos => widget.review.invoices.every((item) =>
      !item.customerAmbiguous &&
      (item.cancellation != null ||
          item.termEstablished ||
          item.paymentTermDays != null));
  int get _plazosPendientes => widget.review.invoices
      .map((item) => item.customerKey)
      .toSet()
      .where((key) => widget.review.invoices.any((item) =>
          item.customerKey == key &&
          !item.termEstablished &&
          item.paymentTermDays == null))
      .length;

  Future<void> _aplicarATodas(String value) async {
    if (_asignadas > 0) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (_) => HgAlertDialog(
          title: const Text('Reemplazar asignaciones'),
          content: const Text(
              'Ya existen selecciones individuales. ¿Deseas reemplazarlas todas?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Reemplazar')),
          ],
        ),
      );
      if (replace != true) {
        setState(() => _masivo = null);
        return;
      }
    }
    final pagos = widget.review.invoices.where((item) => item.pago != null);
    if (value == _vendedorAnulacion && pagos.isNotEmpty) {
      final remove = await _confirmarQuitarPagos(
        pagos.length == 1
            ? 'La factura marcada como pagada quedará anulada. Para continuar se quitará su pago.'
            : '${pagos.length} facturas marcadas como pagadas quedarán anuladas. Para continuar se quitarán sus pagos.',
      );
      if (!remove) {
        setState(() => _masivo = null);
        return;
      }
    }
    InvoiceCancellation? cancellation;
    if (value == _vendedorAnulacion) {
      cancellation = await _askCancellation(widget.review.invoices.first);
      if (cancellation == null || !mounted) {
        setState(() => _masivo = null);
        return;
      }
    }
    setState(() {
      _masivo = value;
      for (final invoice in widget.review.invoices) {
        invoice.vendedor = value == _vendedorAnulacion
            ? null
            : canonicalSellerCode(value, widget.vendedores);
        invoice.cancellation = cancellation;
        if (value == _vendedorAnulacion) invoice.pago = null;
      }
    });
  }

  Future<bool> _confirmarQuitarPagos(String message) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => HgAlertDialog(
          title: const Text('Quitar pago completo'),
          content: Text('$message\n\n¿Deseas continuar?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Conservar pago'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Quitar pago'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cambiarVendedor(
    ReviewableInvoice invoice,
    String? value,
  ) async {
    if (value == _vendedorAnulacion || value == 'ANUL') {
      if (invoice.pago != null) {
        final remove = await _confirmarQuitarPagos(
          'La factura ${invoice.factura.secuencial} está marcada como pagada. '
          'Para registrar un estado de anulación se quitará el pago.',
        );
        if (!remove || !mounted) return;
      }
      final cancellation = await _askCancellation(invoice);
      if (!mounted || cancellation == null) return;
      setState(() {
        invoice.vendedor = null;
        invoice.pago = null;
        invoice.cancellation = cancellation;
        _masivo = null;
      });
      return;
    }
    if (invoice.cancellation != null) {
      setState(() => invoice.cancellation = null);
    }
    if (value == _vendedorAnulacion && invoice.pago != null) {
      final remove = await _confirmarQuitarPagos(
        'La factura ${invoice.factura.secuencial} está marcada como pagada. '
        'Para asignar ANULADA se quitará el pago.',
      );
      if (!remove || !mounted) return;
      invoice.pago = null;
    }
    final canonical = canonicalSellerCode(value, widget.vendedores);
    if (value != null && canonical == null) return;
    if (!mounted) return;
    setState(() {
      invoice.vendedor = canonical;
      _masivo = null;
    });
  }

  Future<InvoiceCancellation?> _askCancellation(ReviewableInvoice invoice) {
    return showInvoiceCancellationDialog(
      context,
      reference: invoice.factura.secuencial,
      initialStatus: InvoiceOperationalStatus.pendingVerification,
    );
  }

  Future<void> _editarPago(ReviewableInvoice invoice) async {
    if (invoice.vendedor == _vendedorAnulacion) return;
    final payment = await showPaymentEditorDialog(
      context: context,
      title: 'Pago completo · factura ${invoice.factura.secuencial}',
      initialPayment: invoice.pago ?? Abono(valor: invoice.factura.total),
      availableBalance: invoice.factura.total,
      initialFullPayment: true,
      lockFullPayment: true,
      defaultDateToToday: invoice.pago == null,
    );
    if (!mounted || payment?.payment == null) return;
    setState(() => invoice.pago = payment!.payment);
  }

  Future<void> _quitarPago(ReviewableInvoice invoice) async {
    final remove = await _confirmarQuitarPagos(
      'La factura ${invoice.factura.secuencial} dejará de importarse pagada.',
    );
    if (remove && mounted) setState(() => invoice.pago = null);
  }

  List<ReviewableInvoice> get _pagablesEnContado => widget.review.invoices
      .where((item) =>
          _esContado(item) &&
          item.cancellation == null &&
          item.pago == null &&
          item.factura.total > .005)
      .toList();

  Future<void> _marcarTodasComoPagadas() async {
    final items = _pagablesEnContado;
    if (items.isEmpty) return;
    final total =
        items.fold<double>(0, (sum, item) => sum + item.factura.total);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => HgAlertDialog(
            title: const Text('Marcar todas como pagadas'),
            content: Text('${items.length} factura(s) por un total de '
                '\$${total.toStringAsFixed(2)}. Los pagos quedarán como borradores hasta importar.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Confirmar')),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() {
      for (final item in items) {
        item.pago = Abono(valor: item.factura.total);
      }
    });
  }

  Future<void> _quitarPagosDeTodas() async {
    final items = widget.review.invoices
        .where((item) => _esContado(item) && item.pago != null)
        .toList();
    if (items.isEmpty) return;
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (_) => HgAlertDialog(
            title: const Text('Quitar pagos de todas'),
            content: Text(
                'Se quitarán los pagos de ${items.length} factura(s) antes de importar.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Quitar pagos')),
            ],
          ),
        ) ??
        false;
    if (confirmed && mounted) {
      setState(() {
        for (final item in items) {
          item.pago = null;
        }
      });
    }
  }

  Future<bool> _confirmarDescarte() async {
    if (_asignadas == 0) return true;
    return await showDialog<bool>(
          context: context,
          builder: (_) => HgAlertDialog(
            title: const Text('Descartar asignaciones'),
            content: const Text(
                'Las selecciones de vendedor se perderán y no se importará ninguna factura.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Continuar revisando')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Descartar')),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = _tabDisponible();
    final visibles = _facturasDeTab(activeTab);
    final tabCounts =
        List<int>.generate(3, (index) => _facturasDeTab(index).length);
    final mobile = MediaQuery.sizeOf(context).width < 700;
    return PopScope(
      canPop: _asignadas == 0,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && await _confirmarDescarte() && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: mobile ? EdgeInsets.zero : const EdgeInsets.all(12),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: mobile
                ? const BoxConstraints.expand()
                : const BoxConstraints(maxWidth: 1050, maxHeight: 820),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xff171217),
                borderRadius: BorderRadius.circular(mobile ? 0 : 22),
                border: Border.all(color: const Color(0xff493a49)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: Column(children: [
                  Container(
                    padding: EdgeInsets.fromLTRB(mobile ? 14 : 20,
                        mobile ? 12 : 16, mobile ? 4 : 8, mobile ? 10 : 12),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xff591530), Color(0xff3d1a4a)],
                      ),
                    ),
                    child: Row(children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text('Revisar facturas',
                                style: TextStyle(
                                    fontSize: mobile ? 20 : 24,
                                    fontWeight: FontWeight.w700)),
                            const Text(
                                'Asigna vendedor y plazo antes de importar',
                                style: TextStyle(
                                    fontSize: 13.5, color: Color(0xffbbafba))),
                            Text(
                                '$_asignadas con vendedor · $_plazosPendientes plazos pendientes'),
                          ])),
                      IconButton(
                          tooltip: 'Cancelar importación',
                          onPressed: () async {
                            if (await _confirmarDescarte() && context.mounted) {
                              Navigator.pop(context);
                            }
                          },
                          icon: const Icon(Icons.close)),
                    ]),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                        mobile ? 14 : 20, 0, mobile ? 14 : 20, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: LinearProgressIndicator(
                            minHeight: 7,
                            value: widget.review.invoices.isEmpty
                                ? 0
                                : _asignadas / widget.review.invoices.length,
                            backgroundColor: const Color(0xff2d232e),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xff72b88a)),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                            '$_asignadas de ${widget.review.invoices.length} con vendedor · $_plazosPendientes sin plazo',
                            style: const TextStyle(
                                color: Color(0xffbbafba), fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: mobile ? 14 : 20),
                    child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                              width: 300,
                              child: HgSelectField<String>(
                                key: const ValueKey('assign-all-seller'),
                                // ignore: deprecated_member_use
                                value: _masivo,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                    labelText: 'Asignar vendedor a todas'),
                                items: [
                                  const DropdownMenuItem(
                                    value: _vendedorAnulacion,
                                    child: Text(_vendedorAnulacion),
                                  ),
                                  ...widget.vendedores.map((v) =>
                                      DropdownMenuItem(
                                          value: v.codigo,
                                          child: Text(v.etiqueta,
                                              overflow:
                                                  TextOverflow.ellipsis))),
                                ],
                                onChanged: (value) {
                                  if (value != null) _aplicarATodas(value);
                                },
                              )),
                          SizedBox(
                              width: 190,
                              child: TextFormField(
                                initialValue: _plazoMasivo,
                                enabled: widget.review.invoices.any((item) =>
                                    !item.termEstablished &&
                                    !item.customerAmbiguous),
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly
                                ],
                                decoration: const InputDecoration(
                                    labelText: 'Asignar días a pendientes'),
                                onChanged: (value) {
                                  final days = int.tryParse(value);
                                  final validDays = days != null &&
                                          days >= 0 &&
                                          days <= _maxPaymentTermDays
                                      ? days
                                      : null;
                                  setState(() {
                                    _plazoMasivo = value;
                                    for (final invoice in widget.review.invoices
                                        .where((i) =>
                                            !i.termEstablished &&
                                            !i.customerAmbiguous)) {
                                      invoice.paymentTermDays = validDays;
                                    }
                                  });
                                },
                              )),
                        ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                          children: List.generate(3, (index) {
                        const labels = [
                          'Sin plazo de días',
                          'Al contado',
                          'A crédito'
                        ];
                        final enabled = tabCounts[index] > 0;
                        final colors = Theme.of(context).colorScheme;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            key: ValueKey('invoice-tab-$index'),
                            onTap: enabled
                                ? () => setState(() => _selectedTab = index)
                                : null,
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: activeTab == index
                                    ? colors.primaryContainer
                                    : colors.surface,
                                border: Border.all(
                                    color: activeTab == index
                                        ? colors.primary
                                        : colors.outlineVariant,
                                    width: activeTab == index ? 2 : 1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(labels[index],
                                        style: TextStyle(
                                            fontWeight: activeTab == index
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            color: enabled
                                                ? null
                                                : colors.onSurface
                                                    .withValues(alpha: .45))),
                                    const SizedBox(width: 8),
                                    CircleAvatar(
                                        radius: 10,
                                        backgroundColor: enabled
                                            ? colors.secondaryContainer
                                            : colors.surfaceContainerHighest,
                                        child: Text('${tabCounts[index]}',
                                            style:
                                                const TextStyle(fontSize: 11))),
                                  ]),
                            ),
                          ),
                        );
                      })),
                    ),
                  ),
                  if (_faltanVendedores > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Text(
                        'Faltan $_faltanVendedores factura(s) normales sin vendedor; no se puede importar.',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                  if (activeTab == 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Wrap(spacing: 8, children: [
                        OutlinedButton.icon(
                          onPressed: _pagablesEnContado.isEmpty
                              ? null
                              : _marcarTodasComoPagadas,
                          icon: const Icon(Icons.done_all),
                          label: const Text('Marcar todas como pagadas'),
                        ),
                        TextButton(
                          onPressed: widget.review.invoices.any((item) =>
                                  _esContado(item) && item.pago != null)
                              ? _quitarPagosDeTodas
                              : null,
                          child: const Text('Quitar pagos de todas'),
                        ),
                      ]),
                    ),
                  if (widget.vendedores.isEmpty)
                    const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                            'No hay vendedores disponibles en el catálogo sincronizado; ANULADA sigue disponible.')),
                  if (widget.review.invoices
                      .any((item) => item.customerAmbiguous))
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                            'Hay clientes ambiguos. Corrige o vincula su perfil antes de importar; no se seleccionará uno automáticamente.',
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error))),
                  const Divider(),
                  Expanded(
                      child: ListView.builder(
                    shrinkWrap: true,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(2000),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: visibles.length,
                    itemBuilder: (_, index) {
                      final invoice = visibles[index];
                      final firstForCustomer = widget.review.invoices
                          .firstWhere((item) =>
                              item.customerKey == invoice.customerKey);
                      return _InvoiceReviewCard(
                          invoice: invoice,
                          showTermEditor: identical(invoice, firstForCustomer),
                          vendedores: widget.vendedores,
                          onSellerChanged: (value) =>
                              _cambiarVendedor(invoice, value),
                          onEditPayment: () => _editarPago(invoice),
                          onRemovePayment: () => _quitarPago(invoice),
                          onTermChanged: (days) => setState(() {
                                for (final sameCustomer
                                    in widget.review.invoices.where((item) =>
                                        item.customerKey ==
                                            invoice.customerKey &&
                                        !item.termEstablished)) {
                                  sameCustomer.paymentTermDays = days;
                                }
                              }),
                          onEsmalteChanged: (value) =>
                              setState(() => invoice.esmaltes = value));
                    },
                  )),
                  if (widget.review.fileIssues.isNotEmpty ||
                      widget.review.issues.isNotEmpty)
                    ExpansionTile(
                        title: Text(
                            '${widget.review.fileIssues.length + widget.review.issues.length} archivo(s) omitido(s)'),
                        children: [
                          ...widget.review.fileIssues.map((e) => ListTile(
                              dense: true,
                              title: Text(e.fileName),
                              subtitle: Text(e.message))),
                          ...widget.review.issues.map((e) => ListTile(
                              dense: true,
                              title: Text(e.fileName),
                              subtitle: Text(e.message))),
                        ]),
                  SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              TextButton(
                                  onPressed: _guardando
                                      ? null
                                      : () async {
                                          if (await _confirmarDescarte() &&
                                              context.mounted) {
                                            Navigator.pop(context);
                                          }
                                        },
                                  child: const Text('Cancelar')),
                              FilledButton.icon(
                                  key: const ValueKey('confirm-invoice-import'),
                                  onPressed: _faltanVendedores > 0 ||
                                          !_plazosListos ||
                                          _guardando
                                      ? null
                                      : () async {
                                          final invalid = widget.review.invoices
                                              .where((item) =>
                                                  item.cancellation == null &&
                                                  !widget.vendedores.any(
                                                      (seller) =>
                                                          seller.codigo ==
                                                          item.vendedor))
                                              .toList();
                                          if (invalid.isNotEmpty) {
                                            await showDialog<void>(
                                              context: context,
                                              builder: (_) => HgAlertDialog(
                                                title: const Text(
                                                    'Vendedor inválido'),
                                                content: Text(invalid
                                                    .map((item) =>
                                                        'Factura ${item.factura.secuencial}: ${item.vendedor ?? 'vacío'}')
                                                    .join('\n')),
                                                actions: [
                                                  TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                              context),
                                                      child:
                                                          const Text('Cerrar'))
                                                ],
                                              ),
                                            );
                                            return;
                                          }
                                          setState(() => _guardando = true);
                                          Navigator.pop(
                                              context,
                                              widget.review.invoices
                                                  .map((item) => FacturaAsignada(
                                                      factura: item.factura,
                                                      vendedor: canonicalSellerCode(
                                                              item.vendedor,
                                                              widget
                                                                  .vendedores) ??
                                                          '',
                                                      paymentTermDays: item
                                                              .termEstablished
                                                          ? null
                                                          : item
                                                              .paymentTermDays,
                                                      pago: item.pago,
                                                      cancellation:
                                                          item.cancellation))
                                                  .toList());
                                        },
                                  icon: const Icon(Icons.upload_file),
                                  label: const Text('Importar facturas')),
                            ]),
                      )),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InvoiceReviewCard extends StatelessWidget {
  const _InvoiceReviewCard(
      {required this.invoice,
      required this.showTermEditor,
      required this.vendedores,
      required this.onSellerChanged,
      required this.onEditPayment,
      required this.onRemovePayment,
      required this.onTermChanged,
      required this.onEsmalteChanged});
  final ReviewableInvoice invoice;
  final bool showTermEditor;
  final List<Vendedor> vendedores;
  final Future<void> Function(String? value) onSellerChanged;
  final Future<void> Function() onEditPayment;
  final Future<void> Function() onRemovePayment;
  final ValueChanged<int?> onTermChanged;
  final ValueChanged<int> onEsmalteChanged;

  @override
  Widget build(BuildContext context) => Card(
        color: const Color(0xff251c26),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: invoice.vendedor == null
                  ? const Color(0xffe17a91)
                  : const Color(0xff493a49)),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(builder: (_, constraints) {
              final info = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('REF. ${invoice.factura.secuencial}',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(
                        'Factura: ${invoice.factura.secuencial}  ·  ${invoice.factura.fecha}'),
                    Text(invoice.factura.cliente,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    if (invoice.factura.nombreComercial.isNotEmpty)
                      Text(invoice.factura.nombreComercial,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                        '\$${invoice.factura.total.toStringAsFixed(2)}  ·  ${invoice.file.fromZip ? invoice.file.sourceName : 'XML directo'}'),
                  ]);
              final selector = HgSelectField<String>(
                key: ValueKey('seller-${invoice.factura.secuencial}'),
                value: canonicalSellerCode(invoice.vendedor, vendedores),
                isExpanded: true,
                decoration: InputDecoration(
                    labelText: 'Vendedor obligatorio',
                    suffixIcon: invoice.vendedor == null
                        ? null
                        : IconButton(
                            tooltip: 'Limpiar vendedor',
                            onPressed: () => onSellerChanged(null),
                            icon: const Icon(Icons.clear))),
                items: [
                  const DropdownMenuItem(
                    value: _vendedorAnulacion,
                    child: Text(_vendedorAnulacion),
                  ),
                  ...vendedores.map((v) => DropdownMenuItem(
                      value: v.codigo,
                      child:
                          Text(v.etiqueta, overflow: TextOverflow.ellipsis))),
                ],
                onChanged: onSellerChanged,
              );
              final plazo = invoice.termEstablished
                  ? Text('Plazo configurado: ${invoice.paymentTermDays} días')
                  : invoice.customerAmbiguous
                      ? Text(invoice.resolutionError!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))
                      : !showTermEditor
                          ? Text(invoice.paymentTermDays == null
                              ? 'Plazo pendiente (se asigna una sola vez por cliente)'
                              : 'Plazo del lote: ${invoice.paymentTermDays} días')
                          : TextFormField(
                              key: ValueKey(
                                  'term-${invoice.factura.secuencial}'),
                              initialValue:
                                  invoice.paymentTermDays?.toString() ?? '',
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly
                              ],
                              decoration: const InputDecoration(
                                  labelText: 'Días de pago obligatorios'),
                              onChanged: (value) {
                                final days = int.tryParse(value);
                                onTermChanged(days != null &&
                                        days >= 0 &&
                                        days <= _maxPaymentTermDays
                                    ? days
                                    : null);
                              },
                            );
              final esmaltes = TextFormField(
                key: ValueKey('esmaltes-${invoice.factura.secuencial}'),
                initialValue: invoice.esmaltes.toString(),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                    labelText: 'Esmaltes', border: OutlineInputBorder()),
                onChanged: (value) =>
                    onEsmalteChanged(int.tryParse(value) ?? 0),
              );
              final payment = invoice.pago;
              final paymentControls = payment == null
                  ? OutlinedButton.icon(
                      key: ValueKey('paid-${invoice.factura.secuencial}'),
                      onPressed: invoice.cancellation != null ||
                              invoice.factura.total <= .005
                          ? null
                          : onEditPayment,
                      icon: const Icon(Icons.payments_outlined),
                      label: const Text('Pagada'),
                    )
                  : Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: .45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(Icons.check_circle,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'Se importará pagada',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ]),
                          Text(
                            '\$${payment.valor.toStringAsFixed(2)}'
                            '${payment.numeroRecibo == null ? '' : ' · Recibo ${payment.numeroRecibo}'}',
                          ),
                          Wrap(
                            spacing: 4,
                            children: [
                              TextButton(
                                key: ValueKey(
                                    'edit-payment-${invoice.factura.secuencial}'),
                                onPressed: invoice.cancellation != null
                                    ? null
                                    : onEditPayment,
                                child: const Text('Editar pago'),
                              ),
                              TextButton(
                                key: ValueKey(
                                    'remove-payment-${invoice.factura.secuencial}'),
                                onPressed: onRemovePayment,
                                child: const Text('Quitar pago'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
              return constraints.maxWidth >= 850
                  ? Row(children: [
                      Expanded(child: info),
                      const SizedBox(width: 16),
                      SizedBox(width: 220, child: selector),
                      const SizedBox(width: 10),
                      SizedBox(width: 170, child: plazo),
                      const SizedBox(width: 10),
                      SizedBox(width: 120, child: esmaltes),
                      const SizedBox(width: 10),
                      SizedBox(width: 190, child: paymentControls),
                    ])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          info,
                          const SizedBox(height: 10),
                          selector,
                          const SizedBox(height: 10),
                          plazo,
                          const SizedBox(height: 10),
                          esmaltes,
                          const SizedBox(height: 10),
                          paymentControls,
                        ]);
            })),
      );
}

class _CancellationDialog extends StatefulWidget {
  const _CancellationDialog({required this.reference});
  final String reference;

  @override
  State<_CancellationDialog> createState() => _CancellationDialogState();
}

class _CancellationDialogState extends State<_CancellationDialog> {
  String _state = 'pending_verification';
  String _method = 'sri';
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  final _note = TextEditingController();
  final _comment = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HgAlertDialog(
        title: Text('Estado de factura ${widget.reference}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
              'Esta opción solo registra en la aplicación una anulación ya realizada ante el SRI o respaldada mediante nota de crédito. No anula el comprobante automáticamente en el SRI.',
            ),
            const SizedBox(height: 16),
            HgSelectField<String>(
              initialValue: _state,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: const [
                DropdownMenuItem(
                    value: 'pending_verification',
                    child: HgDotLabel(
                        'Pendiente de verificar', Color(0xFFFFFF00))),
                DropdownMenuItem(
                  value: 'cancelled',
                  child: HgDotLabel('Anulada', Color(0xFFFF1744)),
                ),
              ],
              onChanged: (value) => setState(() => _state = value!),
            ),
            if (_state == 'cancelled') ...[
              const SizedBox(height: 10),
              HgSelectField<String>(
                initialValue: _method,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Método'),
                items: const [
                  DropdownMenuItem(value: 'sri', child: Text('Anulada en SRI')),
                  DropdownMenuItem(
                      value: 'credit_note', child: Text('Nota de crédito')),
                ],
                onChanged: (value) => setState(() => _method = value!),
              ),
              if (_method == 'credit_note')
                TextField(
                  controller: _note,
                  decoration: const InputDecoration(
                      labelText: 'Número de nota de crédito'),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                    'Fecha de confirmación: ${_date.toIso8601String().substring(0, 10)}'),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    initialDate: _date,
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
            ],
            TextField(
              controller: _comment,
              maxLines: 2,
              decoration:
                  const InputDecoration(labelText: 'Comentario opcional'),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              InvoiceCancellation(
                status: _state == 'cancelled'
                    ? InvoiceOperationalStatus.cancelled
                    : InvoiceOperationalStatus.pendingVerification,
                method: _state == 'cancelled'
                    ? (_method == 'sri'
                        ? InvoiceCancellationMethod.sri
                        : InvoiceCancellationMethod.creditNote)
                    : null,
                confirmedAt: _state == 'cancelled' ? _date : null,
                creditNoteNumber:
                    _state == 'cancelled' && _method == 'credit_note'
                        ? _note.text
                        : null,
                comment: _comment.text,
              ),
            ),
            child: const Text('Guardar estado'),
          ),
        ],
      );
}

class _CargaFacturasScreenState extends State<CargaFacturasScreen> {
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Carga de facturas')),
        body: CargaFacturasView(mes: widget.mes, anio: widget.anio),
      );
}

class CargaFacturasView extends StatefulWidget {
  const CargaFacturasView(
      {super.key,
      required this.mes,
      required this.anio,
      this.onVolver,
      this.onFacturasGuardadas,
      this.vendedores});
  final int mes;
  final int anio;
  final VoidCallback? onVolver;
  final Future<void> Function()? onFacturasGuardadas;
  final List<Vendedor>? vendedores;
  @override
  State<CargaFacturasView> createState() => _CargaFacturasViewState();
}

class _CargaFacturasViewState extends State<CargaFacturasView> {
  final _store = FacturasStore.instance;
  final _filePreparer = const InvoiceFilePreparer();
  final _batchImporter = const InvoiceBatchImporter();
  SupabaseReportesService? _supabaseReportes;
  bool _cargando = false;
  bool _arrastrando = false;
  List<Vendedor> _vendedores = const [];

  @override
  void initState() {
    super.initState();
    _cargarCatalogo();
  }

  Future<void> _cargarCatalogo() async {
    if (widget.vendedores != null) {
      _vendedores = List.unmodifiable(widget.vendedores!);
    } else {
      try {
        final store = VendedoresStore();
        await store.cargar();
        _vendedores = List.unmodifiable(store.vendedores);
      } catch (_) {
        // The application initializes Supabase before reaching this screen.
        // Keeping an empty catalog also makes isolated widget hosts safe.
        _vendedores = const [];
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _seleccionarArchivos() async {
    final resultado = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: kIsWeb,
      type: FileType.custom,
      allowedExtensions: const ['xml', 'zip'],
    );
    if (resultado == null || !mounted) return;
    await _procesarSeleccionados(resultado.files.map((archivo) async {
      final bytes = archivo.bytes ??
          (archivo.path == null
              ? null
              : await File(archivo.path!).readAsBytes());
      return bytes == null
          ? null
          : SelectedInvoiceFile(name: archivo.name, bytes: bytes);
    }));
  }

  Future<void> _procesarArrastrados(List<DropItem> archivos) async {
    final validos = archivos.where((archivo) {
      final nombre = archivo.name.toLowerCase();
      return nombre.endsWith('.xml') || nombre.endsWith('.zip');
    }).toList();
    await _procesarSeleccionados(
      validos.map((archivo) async => SelectedInvoiceFile(
            name: archivo.name,
            bytes: await archivo.readAsBytes(),
          )),
      ignorados: archivos.length - validos.length,
    );
  }

  Future<void> _procesarSeleccionados(
    Iterable<Future<SelectedInvoiceFile?>> archivos, {
    int ignorados = 0,
  }) async {
    if (!mounted) return;
    setState(() {
      _cargando = true;
      _arrastrando = false;
    });
    var procesados = 0;
    var rechazados = ignorados;
    var otroMes = 0;
    var duplicados = 0;
    var directos = 0;
    var zips = 0;
    var encontradosEnZip = 0;
    var zipsConError = 0;
    var importacionConfirmada = false;
    try {
      final seleccionados = <SelectedInvoiceFile>[];
      for (final leer in archivos) {
        try {
          final archivo = await leer;
          if (archivo == null) {
            rechazados++;
          } else {
            seleccionados.add(archivo);
          }
        } catch (_) {
          rechazados++;
        }
      }
      final lote = await _filePreparer.prepare(seleccionados);
      directos = lote.directXmlSelected;
      zips = lote.zipSelected;
      encontradosEnZip = lote.xmlFoundInZips;
      rechazados += lote.issues
          .where((issue) =>
              issue.kind == InvoiceFileIssueKind.unsupported ||
              issue.kind == InvoiceFileIssueKind.tooLarge)
          .length;
      zipsConError = lote.issues
          .where((issue) => issue.kind != InvoiceFileIssueKind.unsupported)
          .length;

      final service = _supabaseReportes ??= SupabaseReportesService();
      final refs = lote.xmlFiles.map((file) {
        try {
          return _store.referenciaDesdeTexto(String.fromCharCodes(file.bytes));
        } catch (_) {
          return null;
        }
      }).whereType<String>();
      final existentes = await service.referenciasExistentesDelReporte(
          refs, widget.anio, widget.mes);
      final revision = _batchImporter.review(lote,
          store: _store, existingReferences: existentes);
      duplicados = revision.issues
          .where((issue) =>
              issue.kind == InvoiceReviewIssueKind.duplicateSelection ||
              issue.kind == InvoiceReviewIssueKind.alreadyExists)
          .length;
      otroMes = revision.issues
          .where((issue) => issue.kind == InvoiceReviewIssueKind.wrongMonth)
          .length;
      rechazados += revision.issues
          .where((issue) => issue.kind == InvoiceReviewIssueKind.invalid)
          .length;
      if (!mounted) return;
      if (revision.invoices.isEmpty) {
        await showDialog<void>(
            context: context,
            builder: (_) => InvoiceIssuesDialog(review: revision));
      } else {
        final resolutions =
            await service.resolverClientesImportacion(revision.invoices);
        applyCustomerImportResolutions(revision.invoices, resolutions);
        if (!mounted) return;
        final asignadas = await showDialog<List<FacturaAsignada>>(
          context: context,
          barrierDismissible: false,
          builder: (_) => InvoiceReviewDialog(
              review: revision,
              vendedores: _vendedores,
              requirePaymentTerms: true),
        );
        if (asignadas == null) return;
        procesados = await service.importarFacturasMensualesAsignadas(
            asignadas, widget.anio, widget.mes);
        for (final item in asignadas) {
          _store.registrar(item.factura);
        }
        await widget.onFacturasGuardadas?.call();
        paymentCalendarRefresh.refresh();
        importacionConfirmada = true;
      }
    } catch (error) {
      unawaited(DiagnosticLogger.instance.error(
        'Importación XML/ZIP',
        'No se pudieron guardar las facturas importadas',
        error: error,
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text('No se pudieron guardar las facturas en la nube: $error'),
          backgroundColor: context.hg.danger,
        ));
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
    if (!importacionConfirmada) return;
    if (!mounted) return;
    final detalle = <String>[
      '$directos XML directo(s)',
      '$zips ZIP seleccionado(s)',
      '$encontradosEnZip XML en ZIP',
      if (duplicados > 0) '$duplicados duplicado(s) omitido(s)',
      if (otroMes > 0) '$otroMes de otro mes',
      if (rechazados > 0) '$rechazados no válido(s)',
      if (zipsConError > 0) '$zipsConError ZIP sin XML o con error',
    ];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content:
          Text('$procesados factura(s) importada(s) · ${detalle.join(' · ')}'),
      backgroundColor: otroMes > 0 ? context.hg.warning : null,
    ));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: LayoutBuilder(builder: (context, constraints) {
          final mobile = constraints.maxWidth < 700;
          return Padding(
            padding: EdgeInsets.all(mobile ? 14 : 22),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (widget.onVolver != null)
                TextButton.icon(
                  onPressed: widget.onVolver,
                  icon: const Icon(Icons.arrow_back, size: 17),
                  label: const Text('Volver al reporte de ventas'),
                ),
              Text('Carga de facturas',
                  style: TextStyle(
                      fontSize: mobile ? 20 : 24, fontWeight: FontWeight.w700)),
              SizedBox.shrink(
                  child: Text(
                      'Facturas de ${widget.mes.toString().padLeft(2, '0')}/${widget.anio}')),
              const SizedBox(height: 4),
              const Text('Importa las facturas del reporte seleccionado',
                  style: TextStyle(fontSize: 13.5, color: Color(0xffbbafba))),
              const SizedBox(height: 18),
              Expanded(
                child: DropTarget(
                  onDragEntered: (_) => setState(() => _arrastrando = true),
                  onDragExited: (_) => setState(() => _arrastrando = false),
                  onDragDone: (detail) => _procesarArrastrados(detail.files),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xff251c26),
                      gradient: const RadialGradient(
                        center: Alignment.topCenter,
                        radius: .9,
                        colors: [Color(0x407a1f3d), Color(0x00251c26)],
                      ),
                      border: Border.all(
                          color: _arrastrando
                              ? const Color(0xffc9a8d4)
                              : const Color(0xff7c5f7a),
                          width: 2),
                      borderRadius: BorderRadius.circular(mobile ? 22 : 22),
                    ),
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                            vertical: 46, horizontal: 22),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(colors: [
                                Color(0xff7a1f3d),
                                Color(0xff3d1a4a)
                              ]),
                              border: Border.all(
                                  color: const Color(0xffc9a24c), width: 2),
                            ),
                            child: const Icon(Icons.cloud_upload_outlined,
                                size: 52, color: Color(0xfff5eff4)),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                vertical: 6, horizontal: 14),
                            decoration: BoxDecoration(
                                color: const Color(0xff433722),
                                borderRadius: BorderRadius.circular(99)),
                            child: Text(
                              'Facturas de ${const [
                                "",
                                "enero",
                                "febrero",
                                "marzo",
                                "abril",
                                "mayo",
                                "junio",
                                "julio",
                                "agosto",
                                "septiembre",
                                "octubre",
                                "noviembre",
                                "diciembre"
                              ][widget.mes.clamp(1, 12)]} ${widget.anio}',
                              style: const TextStyle(
                                  color: Color(0xfff0cf85),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (!mobile) ...[
                            const Text('Arrastra y suelta aquí tus facturas',
                                style: TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 12),
                            const Text('o búscalas en tu equipo',
                                style: TextStyle(
                                    color: Color(0xffbbafba), fontSize: 13)),
                          ],
                          const SizedBox(height: 12),
                          if (_cargando)
                            const CircularProgressIndicator()
                          else
                            FilledButton(
                              onPressed: _seleccionarArchivos,
                              style: FilledButton.styleFrom(
                                padding: EdgeInsets.symmetric(
                                    horizontal: mobile ? 12 : 22),
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14)),
                              ),
                              child: const Text('Seleccionar facturas'),
                            ),
                          const SizedBox.shrink(
                              child: Text('Seleccionar facturas XML o ZIP')),
                          const SizedBox(height: 12),
                          const Wrap(spacing: 8, children: [
                            _UploadChip('XML'),
                            _UploadChip('ZIP'),
                            _UploadChip('Solo de este mes'),
                          ]),
                          const SizedBox(height: 12),
                          const Text(
                              'Se guardan los datos de cada factura, no los archivos.',
                              style: TextStyle(
                                  color: Color(0xffbbafba), fontSize: 13)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          );
        }),
      );

  // ignore: unused_element
  Widget _legacyBuild(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Carga de facturas',
                style: Theme.of(context).textTheme.headlineSmall),
            const Text(
                'Importa las facturas correspondientes al reporte seleccionado'),
            if (widget.onVolver != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                  onPressed: widget.onVolver,
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Volver al reporte de ventas')),
            ],
            const SizedBox(height: 8),
            Expanded(
                child: DropTarget(
              onDragEntered: (_) => setState(() => _arrastrando = true),
              onDragExited: (_) => setState(() => _arrastrando = false),
              onDragDone: (detalle) => _procesarArrastrados(detalle.files),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: double.infinity,
                height: double.infinity,
                decoration: BoxDecoration(
                    color: _arrastrando ? context.hg.hover : Colors.transparent,
                    border: Border.all(
                        color: _arrastrando
                            ? context.hg.burgundy
                            : Theme.of(context).colorScheme.outline,
                        width: _arrastrando ? 3 : 2),
                    borderRadius: BorderRadius.circular(16)),
                child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.cloud_upload,
                      size: 80, color: context.hg.burgundy),
                  const SizedBox(height: 20),
                  Text(
                      'Facturas de ${widget.mes.toString().padLeft(2, '0')}/${widget.anio}',
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  const Text(
                      'Solo se aceptarán facturas XML o ZIP emitidas en este mes. Se guardarán los datos extraídos, no los archivos.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  Text(
                      _arrastrando
                          ? 'Suelta aquí los archivos'
                          : 'Arrastra y suelta aquí tus facturas',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: context.hg.burgundy,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  const Text('o selecciónalas manualmente'),
                  const SizedBox(height: 20),
                  if (_cargando)
                    const CircularProgressIndicator()
                  else
                    FilledButton.icon(
                        onPressed: _seleccionarArchivos,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Seleccionar facturas XML o ZIP')),
                  const SizedBox(height: 20),
                  Text('Facturas en memoria: ${_store.cantidad}'),
                ])),
              ),
            )),
          ]),
        ),
      );
}
