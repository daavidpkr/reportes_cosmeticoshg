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
import 'dialogs/reschedule_reminder_dialog.dart';
import 'dialogs/schedule_invoice_dialog.dart';
import 'payment_calendar_controller.dart';
import 'widgets/calendar_grid.dart';
import 'widgets/pending_invoice_card.dart';
import '../../models/fila_venta.dart';
import '../../widgets/payment_editor_dialog.dart';
import '../../widgets/hg_dialog_shell.dart';
import '../../widgets/hg_month_year_selector.dart';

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
  final ScrollController _detailScrollController = ScrollController();
  final LayerLink _searchLayerLink = LayerLink();
  final GlobalKey _searchFieldKey = GlobalKey();
  final GlobalKey _detailKey = GlobalKey();
  OverlayEntry? _searchOverlay;
  Timer? _searchDebounce;
  int _searchGeneration = 0;
  List<_CalendarSearchHit> _searchResults = const [];
  bool _searchLoading = false;
  String? _searchError;
  Future<List<_CalendarSearchHit>>? _activeSearch;
  String _activeSearchQuery = '';
  bool _searchDropdownOpen = false;
  _CalendarSearchHit? _highlightedHit;
  final Map<String, GlobalKey> _invoiceKeys = {};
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
    _searchFocus.addListener(_searchFocusChanged);
    paymentCalendarRefresh.addListener(_externalRefresh);
    controller.load();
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
    _detailScrollController.dispose();
    _searchDebounce?.cancel();
    _removeSearchOverlay();
    _searchFocus.removeListener(_searchFocusChanged);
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
      // Customer resolution is sufficient to open the detail view. A remote
      // invoice snapshot is helpful but must not discard a valid customer
      // when that secondary request is unavailable.
      snapshot = null;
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
    controller.select(day);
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
    }
  }

  Future<void> _payment(PaymentCalendarEntry entry,
      {bool fullPayment = false}) async {
    if (entry.balance <= .005) return;
    final result = await showPaymentEditorDialog(
      context: context,
      title: 'Registrar abono',
      availableBalance: entry.balance,
      initialPayment: Abono(),
      initialFullPayment: fullPayment,
      lockFullPayment: fullPayment,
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
        paymentMethod: result.payment!.metodoPago!,
        checkNumber: result.payment!.numeroCheque,
        bankId: result.payment!.bancoEmisorCheque,
        checkDate: result.payment!.fechaCheque,
        paymentDate: result.payment!.fecha,
        payInFull: (result.payment!.valor - entry.balance).abs() <= .005);
  }

  Future<void> _paid(PaymentCalendarEntry entry) async {
    if (entry.balance >= 0) return _payment(entry, fullPayment: true);
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => HgDialogShell(
              title: 'Marcar factura como pagada',
              subtitle:
                  'Factura ${entry.invoiceNumber.isEmpty ? entry.facturaId : entry.invoiceNumber}',
              icon: Icons.payments_outlined,
              maxWidth: 520,
              onClose: () => Navigator.pop(context, false),
              footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Marcar como pagada'))
              ]),
              child: Text(
                  'Factura: ${entry.invoiceNumber.isEmpty ? entry.facturaId : entry.invoiceNumber}\nCliente: ${entry.cliente}\nSaldo pendiente: \$${entry.balance.toStringAsFixed(2)}\n\nSe registrará un abono final por el saldo pendiente.\nLa factura no será anulada ni eliminada.'),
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
      String? bankId,
      DateTime? checkDate,
      bool payInFull = false,
      DateTime? paymentDate}) async {
    final saved = await controller.recordPayment(entry, amount,
        comment: comment,
        receiptNumber: receipt,
        paymentMethod: paymentMethod,
        checkNumber: checkNumber,
        bankId: bankId,
        checkDate: checkDate,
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
            final mobile = constraints.maxWidth <= 820;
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
                                child: _detailPanel(context, mobile: false),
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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Calendario de cobros',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Row(children: [
        _headButton(Icons.chevron_left, 'Mes anterior', () => _moveMonth(-1)),
        Expanded(
            child: HgMonthYearSelector(
          years: controller.availableMonthsByYear.keys.toList(),
          monthsByYear: controller.availableMonthsByYear,
          selectedYear: month.year,
          selectedMonth: month.month,
          hierarchicalOnChanged: (year, selectedMonth) {
            if (year == null || selectedMonth == null) return;
            controller.selectMonth(DateTime(year, selectedMonth));
          },
          decoration: const InputDecoration(
            border: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          ),
          isExpanded: true,
        )),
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
      CompositedTransformTarget(
        link: _searchLayerLink,
        child: KeyedSubtree(
          key: _searchFieldKey,
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            onTap: _reopenSearchDropdown,
            onChanged: (value) {
              setState(() {});
              _scheduleGlobalSearch(value);
            },
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submitGlobalSearch(),
            decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.trim().isEmpty
                    ? (_searchLoading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2)))
                        : null)
                    : IconButton(
                        tooltip: 'Limpiar búsqueda',
                        icon: const Icon(Icons.close),
                        onPressed: _clearGlobalSearch),
                hintText: 'Buscar factura o cliente',
                isDense: true),
          ),
        ),
      ),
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

  void _reopenSearchDropdown() {
    final query = _searchController.text.trim();
    if (query.length < 2) return;
    _searchDropdownOpen = true;
    _scheduleSearchOverlay();
    if (_searchResults.isEmpty && _activeSearch == null && !_searchLoading) {
      _runGlobalSearch(query);
    } else {
      _searchOverlay?.markNeedsBuild();
    }
  }

  void _scheduleSearchOverlay() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final valid =
          _searchDropdownOpen && _searchController.text.trim().length >= 2;
      if (valid) {
        _ensureSearchOverlay();
      } else {
        _removeSearchOverlay();
      }
    });
  }

  void _ensureSearchOverlay() {
    if (!mounted) return;
    if (_searchOverlay != null) {
      _searchOverlay!.markNeedsBuild();
      return;
    }
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(builder: _buildSearchOverlay);
    _searchOverlay = entry;
    overlay.insert(entry);
  }

  void _removeSearchOverlay() {
    final entry = _searchOverlay;
    _searchOverlay = null;
    entry?.remove();
  }

  Widget _buildSearchOverlay(BuildContext overlayContext) {
    final target = _searchFieldKey.currentContext?.findRenderObject();
    final targetBox = target is RenderBox && target.attached ? target : null;
    final media = MediaQuery.of(overlayContext);
    final targetOffset = targetBox?.localToGlobal(Offset.zero);
    final targetTop = targetOffset?.dy ?? -1;
    final targetLeft = targetOffset?.dx ?? -1;
    final targetBottom =
        targetBox == null ? -1 : targetTop + targetBox.size.height;
    final visibleBottom =
        media.size.height - media.viewInsets.bottom - media.padding.bottom;
    final availableHeight = visibleBottom - targetBottom - 8;
    if (targetBox == null ||
        targetBottom <= 0 ||
        targetTop >= visibleBottom ||
        availableHeight < 72) {
      return const SizedBox.shrink();
    }

    final query = _searchController.text.trim();
    final results =
        query.length < 2 ? const <_CalendarSearchHit>[] : _searchResults;
    final maxHeight = availableHeight.clamp(72.0, 360.0).toDouble();
    final surface = Theme.of(overlayContext).colorScheme.surface;

    return Stack(children: [
      ..._searchDismissRegions(
        targetTop: targetTop,
        targetLeft: targetLeft,
        targetWidth: targetBox.size.width,
        targetHeight: targetBox.size.height,
        screenWidth: media.size.width,
        screenHeight: media.size.height,
      ),
      CompositedTransformFollower(
        link: _searchLayerLink,
        showWhenUnlinked: false,
        targetAnchor: Alignment.bottomLeft,
        followerAnchor: Alignment.topLeft,
        offset: const Offset(0, 8),
        child: SizedBox(
          width: targetBox.size.width,
          child: Material(
            color: surface,
            elevation: 12,
            shadowColor: Colors.black54,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: _buildSearchOverlayContent(query, results),
            ),
          ),
        ),
      ),
    ]);
  }

  List<Widget> _searchDismissRegions({
    required double targetTop,
    required double targetLeft,
    required double targetWidth,
    required double targetHeight,
    required double screenWidth,
    required double screenHeight,
  }) {
    final targetRight = targetLeft + targetWidth;
    final targetBottom = targetTop + targetHeight;
    Widget dismissRegion(Widget child) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _closeSearchDropdown,
          child: child,
        );

    return [
      if (targetTop > 0)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: targetTop,
          child: dismissRegion(const SizedBox.expand()),
        ),
      if (targetLeft > 0 && targetBottom > targetTop)
        Positioned(
          top: targetTop,
          left: 0,
          width: targetLeft,
          height: targetHeight,
          child: dismissRegion(const SizedBox.expand()),
        ),
      if (targetRight < screenWidth && targetBottom > targetTop)
        Positioned(
          top: targetTop,
          left: targetRight,
          right: 0,
          height: targetHeight,
          child: dismissRegion(const SizedBox.expand()),
        ),
      if (targetBottom < screenHeight)
        Positioned(
          top: targetBottom,
          left: 0,
          right: 0,
          bottom: 0,
          child: dismissRegion(const SizedBox.expand()),
        ),
    ];
  }

  Widget _buildSearchOverlayContent(
      String query, List<_CalendarSearchHit> results) {
    if (_searchLoading && results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: Row(children: [
          SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 10),
          Text('Buscando…'),
        ]),
      );
    }
    if (_searchError != null) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Expanded(child: Text(_searchError!)),
          IconButton(
            tooltip: 'Reintentar',
            onPressed: () => _runGlobalSearch(query),
            icon: const Icon(Icons.refresh),
          ),
        ]),
      );
    }
    if (results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: Text('No se encontraron facturas pendientes.'),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 4),
      itemBuilder: (_, index) => _CalendarSuggestionCard(
        hit: results[index],
        onTap: () => _goToSearchResult(results[index]),
      ),
    );
  }

  void _closeSearchDropdown() {
    _searchDebounce?.cancel();
    _searchGeneration++;
    _activeSearch = null;
    _activeSearchQuery = '';
    _searchDropdownOpen = false;
    _removeSearchOverlay();
    if (mounted) setState(() {});
  }

  Future<void> _goToSearchResult(_CalendarSearchHit hit) async {
    _searchDebounce?.cancel();
    _searchFocus.unfocus();
    _searchController.clear();
    _searchResults = const [];
    _searchError = null;
    _searchLoading = false;
    _searchDropdownOpen = false;
    _removeSearchOverlay();
    _activeSearch = null;
    _activeSearchQuery = '';
    final navigationGeneration = ++_searchGeneration;
    if (mounted) setState(() {});
    controller.visibleMonth =
        DateTime(hit.entry.reminderDate.year, hit.entry.reminderDate.month);
    await controller.load(refresh: true);
    if (!mounted || navigationGeneration != _searchGeneration) return;
    final monthKey =
        '${controller.visibleMonth.year}-${controller.visibleMonth.month}';
    if (controller.loadedMonthKey != monthKey) {
      await controller.load(refresh: true);
      if (!mounted || navigationGeneration != _searchGeneration) return;
    }
    controller.select(hit.entry.reminderDate);
    setState(() => _highlightedHit = hit);
    await _revealInvoiceCard(hit.entry.facturaId);
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (mounted && identical(_highlightedHit, hit)) {
        setState(() => _highlightedHit = null);
      }
    });
  }

  GlobalKey _cardKey(String facturaId) =>
      _invoiceKeys.putIfAbsent(facturaId, GlobalKey.new);

  Future<void> _revealInvoiceCard(String facturaId) async {
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final target = _cardKey(facturaId).currentContext;
    if (target == null) return;
    if (!target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      alignment: .08,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  void _searchFocusChanged() {
    if (_searchFocus.hasFocus) {
      _reopenSearchDropdown();
    }
    if (mounted) setState(() {});
  }

  void _scheduleGlobalSearch(String query) {
    _searchDebounce?.cancel();
    final generation = ++_searchGeneration;
    final trimmed = query.trim();
    _searchError = null;
    if (trimmed.length < 2) {
      _activeSearch = null;
      _activeSearchQuery = '';
      _searchDropdownOpen = false;
      setState(() {
        _searchResults = const [];
        _searchLoading = false;
      });
      _removeSearchOverlay();
      return;
    }
    _searchDropdownOpen = true;
    setState(() => _searchLoading = true);
    _scheduleSearchOverlay();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      _runGlobalSearch(trimmed, generation: generation);
    });
  }

  Future<void> _submitGlobalSearch() async {
    final query = _searchController.text.trim();
    if (query.length < 2) return;
    _searchDebounce?.cancel();
    final results = await _runGlobalSearch(query);
    if (!mounted || _searchController.text.trim() != query) return;
    final exact = results.where((hit) => hit.matchesExactly(query)).toList();
    if (exact.length == 1) await _goToSearchResult(exact.single);
  }

  void _clearGlobalSearch() {
    _searchDebounce?.cancel();
    _searchGeneration++;
    _activeSearch = null;
    _activeSearchQuery = '';
    _searchController.clear();
    _searchResults = const [];
    _searchError = null;
    _searchLoading = false;
    _searchDropdownOpen = false;
    _searchFocus.unfocus();
    setState(() {});
  }

  Future<List<_CalendarSearchHit>> _runGlobalSearch(String query,
      {int? generation}) async {
    final trimmed = query.trim();
    final currentGeneration = generation ?? ++_searchGeneration;
    if (_activeSearch != null && _activeSearchQuery == trimmed) {
      return _activeSearch!;
    }
    _activeSearchQuery = trimmed;
    final future = _fetchGlobalSearch(trimmed);
    _activeSearch = future;
    try {
      final hits = await future;
      if (!mounted || currentGeneration != _searchGeneration) return hits;
      setState(() {
        _searchResults = hits;
        _searchLoading = false;
        _searchError = null;
      });
      _searchOverlay?.markNeedsBuild();
      return hits;
    } catch (_) {
      if (mounted && currentGeneration == _searchGeneration) {
        setState(() {
          _searchResults = const [];
          _searchLoading = false;
          _searchError =
              'No se pudo buscar. Comprueba la conexión e inténtalo de nuevo.';
        });
        _searchOverlay?.markNeedsBuild();
      }
      return const [];
    } finally {
      if (identical(_activeSearch, future)) _activeSearch = null;
    }
  }

  Future<List<_CalendarSearchHit>> _fetchGlobalSearch(String query) async {
    final rows = await SupabaseReportesService()
        .buscarFilasCalendario(query, offset: 0, limit: 50);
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
      final key = '$reference|${dateOnly(scheduled).toIso8601String()}';
      if (seen.add(key)) {
        hits.add(_CalendarSearchHit.fromGlobalRow(row, scheduled));
      }
    }
    hits.sort((a, b) {
      final relevance = a.relevance(query).compareTo(b.relevance(query));
      if (relevance != 0) return relevance;
      final date = a.entry.reminderDate.compareTo(b.entry.reminderDate);
      return date != 0 ? date : a.entry.facturaId.compareTo(b.entry.facturaId);
    });
    return hits;
  }

  Widget _detailPanel(BuildContext context, {required bool mobile}) {
    final day = controller.selectedDay ??
        DateTime(controller.visibleMonth.year, controller.visibleMonth.month);
    final entries =
        controller.grouped[dateOnly(day)] ?? const <PaymentCalendarEntry>[];
    final pending = entries.where((e) => e.balance > .005).toList();
    final total = pending.fold<double>(0, (sum, e) => sum + e.balance);
    if (!mobile) {
      return Card(
        key: _detailKey,
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_longDate(day),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(pending.isEmpty
                  ? 'Sin cobros pendientes'
                  : '${pending.length} ${pending.length == 1 ? 'factura pendiente' : 'facturas pendientes'} · \$${total.toStringAsFixed(2)}'),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: Scrollbar(
              controller: _detailScrollController,
              thumbVisibility: true,
              child: ListView.separated(
                controller: _detailScrollController,
                primary: false,
                padding: const EdgeInsets.all(12),
                itemCount: entries.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, index) => PendingInvoiceCard(
                  key: _cardKey(entries[index].facturaId),
                  entry: entries[index],
                  highlighted: _highlightedHit?.entry.facturaId ==
                      entries[index].facturaId,
                  onEdit: () => _edit(entries[index]),
                  onHistory: () => _history(entries[index], day),
                  onOpenDetail: () => _openInvoiceDetail(entries[index]),
                  onPayment: () => _payment(entries[index]),
                  onPaid: () => _paid(entries[index]),
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: FilledButton(
              onPressed: _canSchedule(day) ? () => _addInvoiceToDay(day) : null,
              child: const Text('+ Añadir factura'),
            ),
          ),
        ]),
      );
    }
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
                  key: _cardKey(entries[i].facturaId),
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

  bool matchesExactly(String query) {
    final normalizedQuery = _normalizeSearch(query);
    return [_entryReference, entry.cliente, entry.nombreComercial]
        .any((value) => _normalizeSearch(value) == normalizedQuery);
  }

  int relevance(String query) {
    final q = _normalizeSearch(query);
    final reference = _normalizeSearch(_entryReference);
    if (reference == q) return 0;
    if (reference.startsWith(q)) return 1;
    if (reference.contains(q)) return 2;
    if (_normalizeSearch(entry.cliente).contains(q)) return 3;
    return 4;
  }

  String get _entryReference => entry.invoiceNumber.trim().isEmpty
      ? entry.facturaId
      : entry.invoiceNumber;
}

String _normalizeSearch(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAllMapped(RegExp('[áàäâã]'), (_) => 'a')
    .replaceAllMapped(RegExp('[éèëê]'), (_) => 'e')
    .replaceAllMapped(RegExp('[íìïî]'), (_) => 'i')
    .replaceAllMapped(RegExp('[óòöôõ]'), (_) => 'o')
    .replaceAllMapped(RegExp('[úùüû]'), (_) => 'u')
    .replaceAll('ñ', 'n');

class _CalendarSuggestionCard extends StatelessWidget {
  const _CalendarSuggestionCard({required this.hit, required this.onTap});

  final _CalendarSearchHit hit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final overdue = hit.entry.reminderDate.isBefore(fechaActualEcuador());
    final accent = overdue ? const Color(0xff00b7ff) : const Color(0xffa84d70);
    final background =
        overdue ? const Color(0xff173142) : const Color(0xff2d2435);
    return Card(
      margin: EdgeInsets.zero,
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent.withValues(alpha: .8)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hit.entry.cliente,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                    if (hit.entry.nombreComercial.trim().isNotEmpty)
                      Text(hit.entry.nombreComercial,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, color: Color(0xffc9a8d4))),
                    Text(
                      'Fact. ${visibleInvoiceReference(hit.entry.invoiceNumber.isEmpty ? hit.entry.facturaId : hit.entry.invoiceNumber)} · ${calendarDate(hit.entry.reminderDate)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5),
                    ),
                  ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('\$${hit.entry.balance.toStringAsFixed(2)}',
                  style: TextStyle(
                      color: accent,
                      fontSize: 14,
                      fontWeight: FontWeight.w700)),
              Text(overdue ? 'Vencida' : 'Pendiente',
                  style: TextStyle(color: accent, fontSize: 10.5)),
              const Icon(Icons.chevron_right, size: 17),
            ]),
          ]),
        ),
      ),
    );
  }
}
