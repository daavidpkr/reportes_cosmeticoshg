import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../models/billing_customer.dart';
import '../../models/customer_history.dart';
import '../../models/payment_calendar_entry.dart';
import '../../models/payment_calendar_rules.dart';
import '../../services/customer_terms_repository.dart';
import '../../services/customer_history_repository.dart';
import '../../services/payment_calendar_repository.dart';
import '../../services/payment_calendar_refresh.dart';
import '../../services/payment_completion.dart';
import '../../services/supabase_reportes_service.dart';
import '../customer_history_screen.dart';
import 'dialogs/day_invoices_dialog.dart';
import 'dialogs/reschedule_reminder_dialog.dart';
import 'dialogs/schedule_invoice_dialog.dart';
import 'payment_calendar_controller.dart';
import 'widgets/calendar_grid.dart';
import 'widgets/pending_invoice_card.dart';
import '../../models/fila_venta.dart';
import '../../widgets/payment_editor_dialog.dart';

const _monthNames = [
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre'
];

class PaymentCalendarScreen extends StatefulWidget {
  const PaymentCalendarScreen(
      {this.repository,
      this.historyRepository,
      this.customerTermsRepository,
      this.initialMonth,
      this.initialDate,
      this.onOpenInvoiceDetail,
      super.key});
  final PaymentCalendarDataSource? repository;
  final CustomerHistoryDataSource? historyRepository;
  final CustomerTermsDataSource? customerTermsRepository;
  final DateTime? initialMonth;
  final DateTime? initialDate;
  final CustomerInvoiceDetail? onOpenInvoiceDetail;
  @override
  State<PaymentCalendarScreen> createState() => _PaymentCalendarScreenState();
}

class _PaymentCalendarScreenState extends State<PaymentCalendarScreen> {
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Calendario de cobros')),
        body: PaymentCalendarView(
          repository: widget.repository,
          historyRepository: widget.historyRepository,
          customerTermsRepository: widget.customerTermsRepository,
          initialMonth: widget.initialMonth,
          initialDate: widget.initialDate,
          onOpenInvoiceDetail: widget.onOpenInvoiceDetail,
        ),
      );
}

class PaymentCalendarView extends StatefulWidget {
  const PaymentCalendarView(
      {this.repository,
      this.initialMonth,
      this.initialDate,
      this.onPaymentPersisted,
      this.onPaymentCompleted,
      this.historyRepository,
      this.customerTermsRepository,
      this.onOpenInvoiceDetail,
      super.key});
  final PaymentCalendarDataSource? repository;
  final DateTime? initialMonth;
  final DateTime? initialDate;
  final Future<void> Function()? onPaymentPersisted;
  final Future<void> Function(FilaVenta invoice)? onPaymentCompleted;
  final CustomerHistoryDataSource? historyRepository;
  final CustomerTermsDataSource? customerTermsRepository;
  final CustomerInvoiceDetail? onOpenInvoiceDetail;
  @override
  State<PaymentCalendarView> createState() => _PaymentCalendarViewState();
}

class _PaymentCalendarViewState extends State<PaymentCalendarView> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _calendarScrollController = ScrollController();
  final GlobalKey _detailKey = GlobalKey();
  Timer? _searchDebounce;
  int _searchGeneration = 0;
  List<_CalendarSearchHit> _searchResults = const [];
  _CalendarSearchHit? _highlightedHit;
  late final CustomerTermsDataSource _customerTerms =
      widget.customerTermsRepository ?? CustomerTermsRepository();
  late final PaymentCalendarController controller = PaymentCalendarController(
      repository: widget.repository ?? PaymentCalendarRepository(),
      initialMonth: widget.initialMonth,
      initialDate: widget.initialDate)
    ..addListener(_changed);
  @override
  void initState() {
    super.initState();
    paymentCalendarRefresh.addListener(_externalRefresh);
    controller.load();
    if (controller.selectedDay == null) {
      controller.select(fechaActualEcuador());
    }
  }

  void _externalRefresh() => controller.load(refresh: true);

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    paymentCalendarRefresh.removeListener(_externalRefresh);
    controller.removeListener(_changed);
    controller.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    _calendarScrollController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _moveMonth(int offset) {
    controller.moveMonth(offset);
  }

  Widget _calendarGrid(bool mobile) {
    return CalendarGrid(
      month: controller.visibleMonth,
      grouped: controller.grouped,
      selected: controller.selectedDay,
      onSelect: _select,
      onAdd: _scheduleOnDay,
      showAddButtons: !mobile,
      showEntryText: kIsWeb || defaultTargetPlatform != TargetPlatform.android,
    );
  }

  Future<void> _select(DateTime day) async {
    controller.select(day);
  }

  bool _canSchedule(DateTime day) =>
      day.weekday < DateTime.saturday &&
      controller.repository is CalendarInvoiceSchedulingDataSource;

  Future<List<PaymentCalendarEntry>?> _addInvoiceToDay(DateTime day) async {
    if (!_canSchedule(day)) return null;
    controller.select(day);
    final source = controller.repository as CalendarInvoiceSchedulingDataSource;
    final facturaId = await showScheduleInvoiceDialog(
      context,
      day: day,
      repository: source,
    );
    if (facturaId == null || !mounted) return null;
    final saved = await controller.scheduleInvoice(facturaId, day);
    if (!mounted) return null;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(saved
          ? 'Factura programada correctamente.'
          : 'No fue posible programar la factura. Verifica que siga pendiente y tenga un plazo configurado.'),
    ));
    if (!saved) return null;
    return controller.grouped[dateOnly(day)] ?? const <PaymentCalendarEntry>[];
  }

  Future<void> _scheduleOnDay(DateTime day) async {
    final refreshed = await _addInvoiceToDay(day);
    if (refreshed == null || !mounted) return;
    controller.select(day);
  }

  Future<void> _openInvoiceDetail(PaymentCalendarEntry entry) async {
    final callback = widget.onOpenInvoiceDetail;
    if (callback == null) return;
    BillingCustomer? customer;
    InvoiceDetailSnapshot? snapshot;
    try {
      final source = controller.repository;
      if (source is CalendarCustomerDataSource) {
        customer = await (source as CalendarCustomerDataSource)
            .resolveCustomer(entry.facturaId);
      }
      snapshot = await SupabaseReportesService()
          .obtenerDetalleFactura(entry.facturaId);
    } catch (_) {
      customer = null;
    }
    if (!mounted || customer == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo identificar al cliente de esta factura.'),
        ));
      }
      return;
    }
    final invoice = snapshot?.invoice;
    final detailInvoice = invoice == null
        ? CustomerHistoryInvoice(
            reference: entry.facturaId,
            invoiceNumber: entry.invoiceNumber,
            date: entry.invoiceDate,
            seller: '',
            reportMonth: '',
            sale: entry.balance,
            paid: 0,
            balance: entry.balance,
            cancelled: false,
            overdue: entry.reminderDate.isBefore(fechaActualEcuador()),
            reminderDate: entry.reminderDate,
            calendarComment: entry.comment,
            payments: const [],
          )
        : CustomerHistoryInvoice(
            reference: invoice.referencia,
            invoiceNumber: invoice.numeroFactura,
            date: DateTime.tryParse(invoice.fecha) ?? entry.invoiceDate,
            seller: invoice.vendedor,
            reportMonth: snapshot!.reportMonth,
            sale: invoice.venta,
            paid: invoice.totalAbonos,
            balance: invoice.saldo.clamp(0, double.infinity).toDouble(),
            cancelled: invoice.anulada,
            overdue: snapshot.overdue,
            operationalStatus: invoice.operationalStatus,
            reminderDate: snapshot.scheduledDate,
            calendarComment: entry.comment,
            scheduleSource: snapshot.scheduleSource,
            payments: invoice.abonos
                .where(esAbonoCanonico)
                .map((payment) => CustomerHistoryPayment(
                      amount: payment.valor,
                      receiptNumber: payment.numeroRecibo,
                      comment: payment.comentario,
                    ))
                .toList(growable: false),
          );
    await callback(detailInvoice, customer);
    if (mounted) await controller.load(refresh: true);
  }

  Future<void> _history(PaymentCalendarEntry entry, DateTime day) async {
    BillingCustomer? customer;
    try {
      final source = controller.repository;
      if (source is CalendarCustomerDataSource) {
        customer = await (source as CalendarCustomerDataSource)
            .resolveCustomer(entry.facturaId);
      }
    } catch (_) {
      customer = null;
    }
    if (!mounted) return;
    if (customer == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo identificar al cliente de esta factura.')));
      return;
    }
    await showDialog<void>(
        context: context,
        builder: (_) => CustomerHistoryScreen(
            customer: customer!,
            repository: widget.historyRepository,
            onEditTerm: _editCustomerTerm,
            onEditHours: (customer, value) async {
              final updated =
                  await _customerTerms.saveBusinessHours(customer.id, value);
              paymentCalendarRefresh.refresh();
              return updated;
            },
            onSchedule: _scheduleCustomer,
            onDelete: _deleteCustomer,
            onOpenInvoiceDetail: widget.onOpenInvoiceDetail));
    if (!mounted) return;
    await controller.load(refresh: true);
    try {
      await widget.onPaymentPersisted?.call();
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pop();
    final refreshed =
        controller.grouped[dateOnly(day)] ?? const <PaymentCalendarEntry>[];
    await showDayInvoicesDialog(context, day, refreshed, _edit, _payment, _paid,
        (item) => _history(item, day),
        onAdd: _canSchedule(day) ? () => _addInvoiceToDay(day) : null);
  }

  Future<int?> _editCustomerTerm(BillingCustomer customer) async {
    final input =
        TextEditingController(text: customer.paymentTermDays?.toString() ?? '');
    final days = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: const Text('Plazo habitual de pago'),
              content: TextField(
                  controller: input,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Días')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(
                        dialogContext, int.tryParse(input.text.trim())),
                    child: const Text('Guardar'))
              ],
            ));
    input.dispose();
    if (days == null || days < 0) return null;
    final impacted = await _customerTerms.previewImpact(customer.id, days);
    if (!mounted) return null;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: const Text('Confirmar plazo'),
              content: Text(impacted == 0
                  ? 'Se guardará el plazo habitual del cliente.'
                  : 'Se actualizarán $impacted facturas existentes con el nuevo plazo.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Confirmar'))
              ],
            ));
    if (confirmed != true) return null;
    await _customerTerms.savePaymentTerm(customer.id, days,
        applyExisting: true);
    paymentCalendarRefresh.refresh();
    return days;
  }

  Future<void> _scheduleCustomer(BillingCustomer customer) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: const Text('Programar facturas pendientes'),
              content: Text(
                  'Se programarán las facturas elegibles de ${customer.name} sin modificar recordatorios existentes.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Programar'))
              ],
            ));
    if (confirmed != true) return;
    await _customerTerms.schedulePending(customer);
    paymentCalendarRefresh.refresh();
  }

  Future<bool> _deleteCustomer(BillingCustomer customer) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
              title: const Text('Eliminar cliente'),
              content: const Text(
                  'Se quitará al cliente del apartado Clientes. Sus facturas, abonos y recordatorios se conservarán.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Eliminar cliente'))
              ],
            ));
    if (confirmed != true) return false;
    await _customerTerms.deleteCustomer(customer);
    paymentCalendarRefresh.refresh();
    return true;
  }

  Future<void> _edit(PaymentCalendarEntry entry) async {
    final originalDay = controller.selectedDay ?? dateOnly(entry.reminderDate);
    final edit = await showRescheduleReminderDialog(context, entry);
    if (edit == null || !mounted) return;
    final saved = await controller.update(entry, edit.date, edit.comment);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved
            ? 'Recordatorio actualizado.'
            : 'No fue posible actualizar el recordatorio. No se guardaron los cambios.')));
    if (saved) {
      controller.select(originalDay);
      final dayEntries =
          controller.grouped[originalDay] ?? const <PaymentCalendarEntry>[];
      if (originalDay.year == controller.visibleMonth.year &&
          originalDay.month == controller.visibleMonth.month) {
        await showDayInvoicesDialog(context, originalDay, dayEntries, _edit,
            _payment, _paid, (entry) => _history(entry, originalDay),
            onAdd: _canSchedule(originalDay)
                ? () => _addInvoiceToDay(originalDay)
                : null);
      }
    }
  }

  Future<void> _payment(PaymentCalendarEntry entry) async {
    if (entry.balance <= .005) return;
    final result = await showPaymentEditorDialog(
      context: context,
      title: 'Registrar abono',
      availableBalance: entry.balance,
      initialPayment: Abono(),
      fullPaymentEnabled: true,
      defaultDateToToday: true,
      invoiceLabel:
          'Factura ${entry.invoiceNumber.isEmpty ? entry.facturaId : entry.invoiceNumber}\n'
          '${entry.cliente}\nSaldo pendiente: \$${entry.balance.toStringAsFixed(2)}',
    );
    if (result == null || !mounted) return;
    await _savePayment(entry, result.payment!.valor,
        comment: result.payment!.comentario,
        receipt: result.payment!.numeroRecibo,
        paymentMethod: result.payment!.metodoPago ?? 'efectivo',
        checkNumber: result.payment!.numeroCheque,
        paymentDate: result.payment!.fecha,
        payInFull: (result.payment!.valor - entry.balance).abs() <= .005);
  }

  Future<void> _paid(PaymentCalendarEntry entry) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Marcar factura como pagada'),
              content: Text(
                  'Factura: ${entry.invoiceNumber.isEmpty ? entry.facturaId : entry.invoiceNumber}\nCliente: ${entry.cliente}\nSaldo pendiente: \$${entry.balance.toStringAsFixed(2)}\n\nSe registrará un abono final por el saldo pendiente.\nLa factura no será anulada ni eliminada.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Marcar como pagada'))
              ],
            ));
    if (confirmed == true && mounted) {
      final saved = await controller.payInFull(entry);
      if (!mounted) return;
      if (saved) {
        try {
          await widget.onPaymentPersisted?.call();
        } catch (_) {}
      }
      await _offerReceiptIfCompleted(entry, saved);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(saved
              ? 'Factura marcada como pagada.'
              : saved
                  ? 'El pago se guardó, pero no se pudieron actualizar los reportes. Usa Actualizar datos.'
                  : 'No fue posible completar el pago. Actualiza e inténtalo nuevamente.')));
    }
  }

  Future<void> _savePayment(PaymentCalendarEntry entry, double amount,
      {String comment = '',
      int? receipt,
      String paymentMethod = 'efectivo',
      String? checkNumber,
      bool payInFull = false,
      DateTime? paymentDate}) async {
    final saved = await controller.recordPayment(entry, amount,
        comment: comment,
        receiptNumber: receipt,
        paymentMethod: paymentMethod,
        checkNumber: checkNumber,
        payInFull: payInFull,
        paymentDate: paymentDate);
    if (!mounted) return;
    if (saved) {
      try {
        await widget.onPaymentPersisted?.call();
      } catch (_) {}
    }
    await _offerReceiptIfCompleted(entry, saved);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved
            ? 'Abono registrado correctamente.'
            : saved
                ? 'El abono se guardó, pero no se pudieron actualizar los reportes. Usa Actualizar datos.'
                : 'No fue posible registrar el abono. El saldo pudo cambiar; actualiza e inténtalo nuevamente.')));
  }

  Future<void> _offerReceiptIfCompleted(
      PaymentCalendarEntry entry, bool persisted) async {
    if (!persisted || widget.onPaymentCompleted == null) return;
    try {
      final detail = await SupabaseReportesService()
          .obtenerDetalleFactura(entry.facturaId);
      final invoice = detail?.invoice;
      if (invoice != null &&
          moneyCents(entry.balance) > 0 &&
          invoiceBalanceCents(invoice) == 0 &&
          !invoice.anulada &&
          !invoice.pendienteVerificacion) {
        await widget.onPaymentCompleted!(invoice);
      }
    } catch (_) {
      // The canonical save succeeded; the optional prompt is best effort.
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(builder: (context, constraints) {
            final mobile = constraints.maxWidth < 760;
            if (mobile) {
              return RefreshIndicator(
                onRefresh: () => controller.load(refresh: true),
                child: SingleChildScrollView(
                  controller: _calendarScrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(children: [
                    _calendarHead(context, true),
                    const SizedBox(height: 12),
                    if (controller.loading)
                      const SizedBox(
                        height: 300,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (controller.error != null)
                      SizedBox(height: 300, child: _errorState())
                    else ...[
                      _calendarGrid(true),
                      const SizedBox(height: 14),
                      _detailPanel(context, mobile: true),
                    ],
                  ]),
                ),
              );
            }
            return Column(children: [
              _calendarHead(context, false),
              const SizedBox(height: 12),
              Expanded(
                child: controller.loading
                    ? const Center(child: CircularProgressIndicator())
                    : controller.error != null
                        ? _errorState()
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _calendarGrid(false)),
                              const SizedBox(width: 16),
                              SizedBox(
                                width: 390,
                                child: SingleChildScrollView(
                                  child: _detailPanel(context, mobile: false),
                                ),
                              ),
                            ],
                          ),
              ),
            ]);
          })));

  Widget _errorState() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(controller.error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => controller.load(refresh: true),
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ]),
      );

  Widget _calendarHead(BuildContext context, bool mobile) {
    final month = controller.visibleMonth;
    final monthEntries = controller.entries;
    final overdue = monthEntries
        .where((e) => e.reminderDate.isBefore(fechaActualEcuador()))
        .toList();
    final total = monthEntries.fold<double>(0, (sum, e) => sum + e.balance);
    final overdueTotal = overdue.fold<double>(0, (sum, e) => sum + e.balance);
    final query = _searchController.text.trim();
    final results =
        query.isEmpty ? const <_CalendarSearchHit>[] : _searchResults;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _headButton(Icons.chevron_left, 'Mes anterior', () => _moveMonth(-1)),
        Expanded(
            child: Text('${_monthNames[month.month - 1]} ${month.year}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700))),
        _headButton(Icons.chevron_right, 'Mes siguiente', () => _moveMonth(1)),
        const SizedBox(width: 8),
        OutlinedButton(
            onPressed: () {
              controller.today();
            },
            child: const Text('Hoy')),
        IconButton(
          tooltip: 'Actualizar calendario',
          onPressed: () => controller.load(refresh: true),
          icon: const Icon(Icons.refresh),
        ),
      ]),
      const SizedBox(height: 8),
      Stack(children: [
        TextField(
          controller: _searchController,
          focusNode: _searchFocus,
          onChanged: (value) {
            setState(() {});
            _scheduleGlobalSearch(value);
          },
          onSubmitted: (_) {
            if (results.isNotEmpty) _goToSearchResult(results.first);
          },
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar factura o cliente',
              isDense: true),
        ),
        if (_searchFocus.hasFocus && query.isNotEmpty)
          Positioned(
            top: 48,
            left: 0,
            right: 0,
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(14),
              child: results.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('No se encontró esa factura.'))
                  : Column(
                      children: results
                          .map((hit) => ListTile(
                                dense: true,
                                title: Text(
                                    'Factura ${visibleInvoiceReference(hit.entry.invoiceNumber.isEmpty ? hit.entry.facturaId : hit.entry.invoiceNumber)}'),
                                subtitle: Text(
                                    '${hit.entry.cliente} · ${calendarDate(hit.entry.reminderDate)}'),
                                onTap: () => _goToSearchResult(hit),
                              ))
                          .toList()),
            ),
          ),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _stat('\$${total.toStringAsFixed(2)}',
            '${monthEntries.length} por cobrar'),
        _stat('\$${overdueTotal.toStringAsFixed(2)}',
            '${overdue.length} vencidas',
            danger: true),
      ]),
    ]);
  }

  Widget _headButton(IconData icon, String tooltip, VoidCallback onPressed) =>
      IconButton.filledTonal(
          tooltip: tooltip, onPressed: onPressed, icon: Icon(icon));

  Widget _stat(String value, String label, {bool danger = false}) => Chip(
        label: Text('$label · $value'),
        side: BorderSide(color: danger ? Colors.lightBlue : Colors.transparent),
      );

  Future<void> _goToSearchResult(_CalendarSearchHit hit) async {
    _searchFocus.unfocus();
    _searchController.clear();
    _searchResults = const [];
    _searchGeneration++;
    controller.visibleMonth =
        DateTime(hit.entry.reminderDate.year, hit.entry.reminderDate.month);
    await controller.load(refresh: true);
    if (!mounted) return;
    controller.select(hit.entry.reminderDate);
    setState(() => _highlightedHit = hit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _detailKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.08,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (mounted && identical(_highlightedHit, hit)) {
        setState(() => _highlightedHit = null);
      }
    });
  }

  void _scheduleGlobalSearch(String query) {
    _searchDebounce?.cancel();
    final generation = ++_searchGeneration;
    if (query.trim().isEmpty) {
      setState(() => _searchResults = const []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final rows = await SupabaseReportesService().buscarFilasGlobales(
          query,
          offset: 0,
          limit: 30,
        );
        if (!mounted || generation != _searchGeneration) return;
        final hits = <_CalendarSearchHit>[];
        final seen = <String>{};
        for (final row in rows) {
          final scheduled = row.paymentDate;
          final reference = row.row.referencia.trim();
          if (scheduled == null ||
              reference.isEmpty ||
              row.row.anulada ||
              row.row.saldo <= .005) {
            continue;
          }
          if (!seen.add(reference)) continue;
          hits.add(_CalendarSearchHit.fromGlobalRow(row, scheduled));
        }
        setState(() => _searchResults = hits);
      } catch (_) {
        if (mounted && generation == _searchGeneration) {
          setState(() => _searchResults = const []);
        }
      }
    });
  }

  Widget _detailPanel(BuildContext context, {required bool mobile}) {
    final day = controller.selectedDay ?? dateOnly(fechaActualEcuador());
    final entries =
        controller.grouped[dateOnly(day)] ?? const <PaymentCalendarEntry>[];
    final pending = entries.where((e) => e.balance > .005).toList();
    final total = pending.fold<double>(0, (sum, e) => sum + e.balance);
    return Card(
      key: _detailKey,
      clipBehavior: Clip.antiAlias,
      margin: mobile ? EdgeInsets.zero : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_longDate(day),
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(pending.isEmpty
                ? 'Sin cobros pendientes'
                : '${pending.length} ${pending.length == 1 ? 'factura pendiente' : 'facturas pendientes'} · \$${total.toStringAsFixed(2)}'),
          ]),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                PendingInvoiceCard(
                  key: ValueKey('calendar-card-${entries[i].facturaId}'),
                  entry: entries[i],
                  highlighted:
                      _highlightedHit?.entry.facturaId == entries[i].facturaId,
                  onEdit: () => _edit(entries[i]),
                  onHistory: () => _history(entries[i], day),
                  onOpenDetail: () => _openInvoiceDetail(entries[i]),
                  onPayment: () => _payment(entries[i]),
                  onPaid: () => _paid(entries[i]),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed:
                    _canSchedule(day) ? () => _addInvoiceToDay(day) : null,
                child: const Text('+ Añadir factura'),
              ),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text('No hay facturas para este día.'),
                ),
            ],
          ),
        ),
      ]),
    );
  }

  String _longDate(DateTime date) {
    const weekdays = [
      'lunes',
      'martes',
      'miércoles',
      'jueves',
      'viernes',
      'sábado',
      'domingo'
    ];
    return '${weekdays[date.weekday - 1]}, ${date.day} de ${_monthNames[date.month - 1].toLowerCase()}';
  }
}

class _CalendarSearchHit {
  const _CalendarSearchHit({required this.entry});

  factory _CalendarSearchHit.fromGlobalRow(
      GlobalInvoiceRow row, DateTime scheduled) {
    final invoiceDate = DateTime.tryParse(row.row.fecha) ?? scheduled;
    return _CalendarSearchHit(
      entry: PaymentCalendarEntry(
        reminderId: 'historical-${row.row.referencia}',
        facturaId: row.row.referencia,
        invoiceNumber: row.row.numeroFactura,
        cliente: row.row.cliente,
        nombreComercial: row.row.nombreComercial,
        invoiceDate: invoiceDate,
        reminderDate: scheduled,
        balance: row.row.saldo.clamp(0, double.infinity).toDouble(),
      ),
    );
  }

  final PaymentCalendarEntry entry;
}
