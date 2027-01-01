import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/billing_customer.dart';
import '../models/bulk_schedule_review.dart';
import '../models/customer_history.dart';
import '../services/bulk_schedule_review_repository.dart';
import '../services/customer_terms_repository.dart';
import '../services/customer_history_repository.dart';
import '../services/payment_calendar_refresh.dart';
import '../services/reporte_exporter.dart';
import '../widgets/hg_dialog_shell.dart';
import '../widgets/hg_alert_dialog.dart';
import '../widgets/hg_menu_widgets.dart';
import '../widgets/customer_invoice_mini_panel.dart';
import '../theme/hg_theme.dart';
import 'customer_history_screen.dart';

String _invoiceCountLabel(int count) =>
    '$count ${count == 1 ? 'factura vencida' : 'facturas vencidas'}';

String _customerVisibleCode(BillingCustomer customer) {
  final match = RegExp(r'^N\d+', caseSensitive: false)
      .firstMatch(customer.name.trim())
      ?.group(0);
  if (match != null) return match.toUpperCase();
  final reference = customer.contactInvoiceReference?.trim();
  return reference?.isNotEmpty == true ? reference! : 'Cliente';
}

BillingCustomer _presentationCustomer(BillingCustomer customer) =>
    BillingCustomer(
      id: _customerVisibleCode(customer),
      name: customer.name,
      commercialName: customer.commercialName,
      paymentTermDays: customer.paymentTermDays,
      businessHours: customer.businessHours,
      address: customer.address,
      phone: customer.phone,
      email: customer.email,
      buyerIdentification: customer.buyerIdentification,
      contactInvoiceDate: customer.contactInvoiceDate,
      contactInvoiceReference: customer.contactInvoiceReference,
      configurationActive: customer.configurationActive,
      invoiceCount: customer.invoiceCount,
      debt: customer.debt,
      overdueDebt: customer.overdueDebt,
      overdueInvoiceCount: customer.overdueInvoiceCount,
      pendingInvoiceCount: customer.pendingInvoiceCount,
      nextCollectionDate: customer.nextCollectionDate,
      overdue: customer.overdue,
    );

class ClientesScreen extends StatefulWidget {
  const ClientesScreen(
      {this.repository,
      this.historyRepository,
      this.bulkReviewRepository,
      this.onOpenInvoiceDetail,
      this.onToggleTheme,
      super.key});
  final CustomerTermsDataSource? repository;
  final CustomerHistoryDataSource? historyRepository;
  final BulkScheduleReviewDataSource? bulkReviewRepository;
  final CustomerInvoiceDetail? onOpenInvoiceDetail;
  final VoidCallback? onToggleTheme;
  @override
  State<ClientesScreen> createState() => _ClientesScreenState();
}

class _ClientesScreenState extends State<ClientesScreen> {
  late final CustomerTermsDataSource _repository =
      widget.repository ?? CustomerTermsRepository();
  late final BulkScheduleReviewDataSource _bulkReviewRepository =
      widget.bulkReviewRepository ?? BulkScheduleReviewRepository();
  late Future<List<BillingCustomer>> _customers = _repository.listCustomers();
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _sort = 'recent';
  String _status = 'todos';
  Object? _selectedTerm;
  static const pendingTerm = 'pending';
  bool _bulkBusy = false;
  BulkScheduleReview? _lastBulkReview;
  bool _exporting = false;

  Future<void> _downloadCustomers() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      // Always query again: export is not tied to the rendered/search result.
      final customers = await _repository.listCustomers();
      final result = await ReporteExporter().guardarClientes(customers);
      if (mounted) _message(result.confirmationMessage);
    } catch (error) {
      if (mounted) {
        _message('No se pudo guardar el listado de clientes: $error');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _reload() async {
    final next = _repository.listCustomers();
    setState(() {
      _customers = next;
    });
    await next;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normalizedSearch(String value) {
    var result = value.trim().toLowerCase();
    const replacements = <String, String>{
      '\u00e1': 'a',
      '\u00e9': 'e',
      '\u00ed': 'i',
      '\u00f3': 'o',
      '\u00fa': 'u',
      '\u00fc': 'u',
      '\u00f1': 'n',
    };
    for (final entry in replacements.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result.replaceAll(RegExp(r'\s+'), ' ');
  }

  List<Object> _terms(List<BillingCustomer> customers) {
    final numeric = customers
        .map((customer) => customer.paymentTermDays)
        .whereType<int>()
        .toSet()
        .toList()
      ..sort();
    return <Object>[
      ...numeric,
      if (customers.any((customer) => customer.paymentTermDays == null))
        pendingTerm,
    ];
  }

  bool _matches(BillingCustomer customer) {
    final queries = _query
        .split(',')
        .map(_normalizedSearch)
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    final searchable = _normalizedSearch(
        '${customer.id} ${customer.name} ${customer.commercialName}');
    final matchesQuery =
        queries.isEmpty || queries.any((query) => searchable.contains(query));
    final matchesTerm = _selectedTerm == null ||
        (_selectedTerm == pendingTerm
            ? customer.paymentTermDays == null
            : customer.paymentTermDays == _selectedTerm);
    final matchesStatus = _status == 'todos' ||
        (_status == 'atrasado' && customer.debt > .005 && customer.overdue) ||
        (_status == 'cobrar' && customer.debt > .005) ||
        (_status == 'dia' && customer.debt <= .005);
    return matchesQuery && matchesTerm && matchesStatus;
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _selectedTerm = null;
    });
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<int?> _edit(BillingCustomer c) async {
    final days = await showDialog<int>(
        context: context, builder: (_) => _PaymentTermDialog(customer: c));
    if (days == null || !mounted) return null;
    final impacted = await _repository.previewImpact(c.id, days);
    final count =
        await _repository.savePaymentTerm(c.id, days, applyExisting: true);
    _message(impacted == 0
        ? 'Plazo habitual guardado.'
        : 'Plazo guardado y $count facturas programadas.');
    await _reload();
    return days;
  }

  Future<BillingCustomer> _editHours(
          BillingCustomer customer, String? businessHours) async =>
      _repository.saveBusinessHours(customer.id, businessHours);

  Future<bool> _delete(BillingCustomer c) async {
    final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _OperationDialog(
            title: 'Eliminar cliente',
            customer: c,
            confirmLabel: 'Eliminar cliente',
            destructive: true,
            body:
                'Se eliminará a este cliente únicamente del apartado Clientes.\n\nLas facturas, abonos y recordatorios relacionados se conservarán sin cambios.',
            operation: () => _repository.deleteCustomer(c)));
    if (ok != true || !mounted) return false;
    _message(
        'Cliente eliminado del apartado Clientes. Sus facturas y recordatorios se conservaron.');
    await _reload();
    return true;
  }

  Future<void> _schedule(BillingCustomer c) async {
    CustomerSchedulingResult? result;
    final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _OperationDialog(
            title: 'Programar facturas pendientes',
            customer: c,
            confirmLabel: 'Programar',
            body:
                'Se buscarán las facturas con saldo de este cliente que todavía no tengan recordatorio en el calendario.\n\nPlazo configurado: ${c.paymentTermDays} días\n\nLos recordatorios existentes no serán modificados.',
            operation: () async {
              result = await _repository.schedulePending(c);
            }));
    if (ok != true || result == null || !mounted) return;
    if (result!.createdCount == 0) {
      _message(
          'Todas las facturas elegibles de este cliente ya están programadas.');
    } else if (result!.skippedCount > 0) {
      _message(
          'Se programaron ${result!.createdCount} facturas. Otras ${result!.skippedCount} no cumplían las condiciones.');
    } else {
      _message(
          'Se programaron ${result!.createdCount} facturas pendientes en el calendario.');
    }
    await _reload();
  }

  Future<void> _openHistory(BillingCustomer customer) => showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => CustomerHistoryScreen(
          customer: customer,
          repository: widget.historyRepository,
          onEditTerm: _edit,
          onEditHours: _editHours,
          onSchedule: _schedule,
          onDelete: _delete,
          onToggleTheme: widget.onToggleTheme,
          onOpenInvoiceDetail: widget.onOpenInvoiceDetail));

  Future<void> _openDetail(BillingCustomer customer) {
    final callbacks = _CustomerDetailCallbacks(
      customer: _presentationCustomer(customer),
      onEditTerm: () => _edit(customer),
      onSchedule:
          customer.paymentTermDays == null ? null : () => _schedule(customer),
      onHistory: () => _openHistory(customer),
      onHours: () => _openHistory(customer),
      onDelete: () => _delete(customer),
      onOpenInvoices: () =>
          _showCustomerInvoiceMiniPanel(customer, overdueOnly: true),
    );
    if (MediaQuery.sizeOf(context).width > 820) {
      return showDialog<void>(
        context: context,
        barrierColor: const Color(0x99000000),
        barrierDismissible: true,
        builder: (_) => Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: 390,
            height: double.infinity,
            child: _CustomerDetailPanel(callbacks: callbacks),
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
      backgroundColor: Colors.transparent,
      builder: (_) => _CustomerDetailSheet(callbacks: callbacks),
    );
  }

  Future<void> _showCustomerInvoiceMiniPanel(
    BillingCustomer customer, {
    bool overdueOnly = false,
  }) async {
    final repository = widget.historyRepository ?? CustomerHistoryRepository();
    try {
      final result = <CustomerHistoryInvoice>[];
      var offset = 0;
      while (true) {
        final page = await repository.load(
          customerId: customer.id,
          offset: offset,
          status: overdueOnly ? 'overdue' : 'all',
          sort: 'recent',
        );
        result.addAll(page.invoices);
        if (page.invoices.isEmpty || result.length >= page.filteredCount) {
          break;
        }
        offset += page.invoices.length;
      }
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => CustomerInvoiceMiniPanel(
          overdueOnly: overdueOnly,
          invoices: result,
        ),
      );
    } catch (_) {
      if (mounted) {
        _message('No se pudo cargar el detalle de las facturas.');
      }
    }
  }

  Future<void> _reviewSchedules() async {
    if (_bulkBusy) return;
    setState(() => _bulkBusy = true);
    try {
      final preview = await _bulkReviewRepository.preview();
      if (!mounted) return;
      final authorized =
          await _showBulkScheduleDialog(review: preview, preview: true);
      if (authorized == null || !mounted) return;
      if (authorized.isNotEmpty) {
        final confirmed = await _showDialogAfterRouteCompletes<bool>(
            builder: (context) => HgAlertDialog(
                  title: const Text('Confirmar actualizaci\u00f3n masiva'),
                  content: Text(
                      'Programaciones seguras: ${preview.count('safe_to_update')}\nRecordatorios nuevos: ${preview.count('missing_reminders')}\nExcepciones autorizadas: ${authorized.length}\nTotal de facturas que podr\u00edan modificarse: ${preview.count('safe_to_update') + preview.count('missing_reminders') + authorized.length}\n\nSupabase volver\u00e1 a validar cada factura antes de guardar.\n\nLos clientes con plazo cero, sin plazo y las facturas no elegibles permanecer\u00e1n intactos.\n\n\u00bfDeseas continuar?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Volver a revisar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Confirmar y actualizar'))
                  ],
                ));
        if (confirmed != true || !mounted) return;
      }
      final result = await _bulkReviewRepository.apply(preview,
          authorizedExceptionRefs: authorized);
      if (!mounted) return;
      await _bulkReviewRepository.preview();
      if (!mounted) return;
      _lastBulkReview = BulkScheduleReview(
          toleranceDays: result.toleranceDays,
          counts: result.counts,
          items: result.reviewItems);
      paymentCalendarRefresh.refresh();
      await _reload();
      if (!mounted) return;
      await _showBulkScheduleDialog(review: _lastBulkReview!, preview: false);
    } catch (_) {
      _message(
          'No se pudo revisar las programaciones. Int\u00e9ntalo nuevamente.');
    } finally {
      if (mounted) setState(() => _bulkBusy = false);
    }
  }

  Future<Set<String>?> _showBulkScheduleDialog(
      {required BulkScheduleReview review, required bool preview}) async {
    return _showDialogAfterRouteCompletes<Set<String>>(
        builder: (_) => _BulkScheduleDialog(
            review: review,
            preview: preview,
            onOpenCustomer: _openBulkCustomer));
  }

  Future<T?> _showDialogAfterRouteCompletes<T>(
      {required WidgetBuilder builder}) async {
    final route = DialogRoute<T>(
        context: context, barrierDismissible: false, builder: builder);
    final result = await Navigator.of(context).push<T>(route);
    await route.completed;
    return result;
  }

  Future<void> _openBulkCustomer(BulkScheduleItem item) =>
      _openHistory(BillingCustomer(
          id: item.customerId,
          name: item.customer,
          commercialName: item.commercialName,
          paymentTermDays: item.termDays));

  @override
  Widget build(BuildContext context) => _buildReference(context);

  Widget _buildReference(BuildContext context) =>
      FutureBuilder<List<BillingCustomer>>(
        future: _customers,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
                child: TextButton(
                    onPressed: _reload, child: const Text('Reintentar')));
          }
          final values = snapshot.data ?? const <BillingCustomer>[];
          final terms = _terms(values);
          final filtered = values.where(_matches).toList()
            ..sort((a, b) {
              if (_sort == 'name') {
                return a.name.toLowerCase().compareTo(b.name.toLowerCase());
              }
              if (_sort == 'debt') {
                return b.debt.compareTo(a.debt);
              }
              return (b.contactInvoiceDate ?? DateTime(1900))
                  .compareTo(a.contactInvoiceDate ?? DateTime(1900));
            });
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.builder(
              padding: EdgeInsets.fromLTRB(
                  ((MediaQuery.sizeOf(context).width - 1240) / 2)
                      .clamp(16.0, double.infinity),
                  14,
                  ((MediaQuery.sizeOf(context).width - 1240) / 2)
                      .clamp(16.0, double.infinity),
                  24),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: filtered.isEmpty ? 2 : filtered.length + 1,
              itemBuilder: (context, index) {
                if (index > 0) {
                  if (filtered.isEmpty) {
                    return _CustomersEmptyState(
                        filtered: values.isNotEmpty, onClear: _clearFilters);
                  }
                  final customer = filtered[index - 1];
                  return _ReferenceCustomerCard(
                      customer: customer, onOpen: () => _openDetail(customer));
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(builder: (context, box) {
                      final actions =
                          Wrap(spacing: 8, runSpacing: 8, children: [
                        _HeaderAction(
                            key: const ValueKey('review-bulk-schedules'),
                            icon: Icons.calendar_month_outlined,
                            label: 'Revisar programaciones',
                            onTap: _bulkBusy ? null : _reviewSchedules),
                        _HeaderAction(
                            key: const ValueKey('download-customers'),
                            icon: Icons.download_outlined,
                            label: 'Descargar clientes',
                            onTap: _exporting ? null : _downloadCustomers),
                      ]);
                      const title = Text('Clientes',
                          style: TextStyle(
                              fontSize: 21, fontWeight: FontWeight.w700));
                      if (box.maxWidth < 1000) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [title, const SizedBox(height: 8), actions],
                        );
                      }
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [title, actions],
                      );
                    }),
                    const SizedBox(height: 12),
                    _ReferenceCustomerKpis(customers: values),
                    const SizedBox(height: 10),
                    TextField(
                        key: const ValueKey('customer-search'),
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                            hintText: 'Buscar cliente o nombre comercial',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Limpiar búsqueda',
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _query = '');
                                    },
                                    icon: const Icon(Icons.close)))),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: _ReferenceDropdown<Object?>(
                              value: _selectedTerm,
                              items: [null, ...terms],
                              text: (v) => v == null
                                  ? 'Todos los plazos'
                                  : v == pendingTerm
                                      ? 'Pendiente'
                                      : '$v días',
                              onChanged: (v) =>
                                  setState(() => _selectedTerm = v))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: _ReferenceDropdown<String>(
                              value: _sort,
                              items: const ['recent', 'name', 'debt'],
                              text: (v) => {
                                    'recent': 'Más recientes',
                                    'name': 'Nombre A-Z',
                                    'debt': 'Mayor deuda'
                                  }[v]!,
                              onChanged: (v) =>
                                  setState(() => _sort = v ?? _sort))),
                    ]),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final item in const [
                            ('todos', 'Todos'),
                            ('atrasado', 'Con facturas vencidas'),
                            ('cobrar', 'Por cobrar'),
                            ('dia', 'Al día')
                          ])
                            Padding(
                                padding: const EdgeInsets.only(right: 7),
                                child: ChoiceChip(
                                    label: Text(item.$2),
                                    selected: _status == item.$1,
                                    selectedColor: switch (item.$1) {
                                      'todos' => context.hg.burgundy,
                                      'atrasado' =>
                                        context.hg.overdueBackground,
                                      'cobrar' => context.hg.warningContainer,
                                      _ => context.hg.positiveContainer,
                                    },
                                    labelStyle: TextStyle(
                                      color: _status == item.$1
                                          ? switch (item.$1) {
                                              'todos' => Colors.white,
                                              'atrasado' =>
                                                context.hg.overdueForeground,
                                              'cobrar' => context.hg.warning,
                                              _ => context.hg.positive,
                                            }
                                          : context.hg.mutedText,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    onSelected: (_) =>
                                        setState(() => _status = item.$1))),
                        ])),
                    const SizedBox(height: 8),
                  ],
                );
              },
            ),
          );
        },
      );

  /* Legacy layout retained below for reference.
  Widget _legacyBuild(BuildContext context) => RefreshIndicator(
      onRefresh: _reload,
      child: FutureBuilder<List<BillingCustomer>>(
        future: _customers,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return ListView(children: const [
              Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(child: CircularProgressIndicator()))
            ]);
          }
          if (snapshot.hasError) {
            return ListView(children: [
              ListTile(
                  title: const Text('No se pudieron cargar los clientes.'),
                  trailing: TextButton(
                      onPressed: _reload, child: const Text('Reintentar')))
            ]);
          }
          final values = snapshot.data ?? const [];
          final terms = _terms(values);
          if (_selectedTerm != null && !terms.contains(_selectedTerm)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _selectedTerm = null);
            });
          }
          final filtered = values.where(_matches).toList()
            ..sort((a, b) {
              switch (_sort) {
                case 'name':
                  return a.name.toLowerCase().compareTo(b.name.toLowerCase());
                case 'debt':
                  return b.debt.compareTo(a.debt);
                default:
                  return (b.contactInvoiceDate ?? DateTime(1900))
                      .compareTo(a.contactInvoiceDate ?? DateTime(1900));
              }
            });
          return ListView.builder(
              // ignore: deprecated_member_use
              cacheExtent: 10000,
              padding: const EdgeInsets.all(16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: filtered.isEmpty ? 4 : filtered.length + 3,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Clientes',
                                style: TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.bold)),
                            SizedBox(height: 4),
                            Text(
                                'Configura los plazos de pago y administra la programación de cobros.')
                          ]));
                }
                if (index == 1) {
                  return _CustomerSummaryCards(customers: values);
                }
                if (index == 2) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(children: [
                      LayoutBuilder(builder: (context, box) {
                        final review = Tooltip(
                          message:
                              'Revisar y actualizar las fechas de cobro seg\u00fan los plazos actuales',
                          child: Semantics(
                            button: true,
                            label:
                                'Revisar programaciones de todas las facturas pendientes',
                            child: FilledButton.icon(
                              key: const ValueKey('review-bulk-schedules'),
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 48)),
                              onPressed: _bulkBusy ? null : _reviewSchedules,
                              icon: _bulkBusy
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2))
                                  : const Icon(Icons.calendar_month_outlined),
                              label: const Text('Revisar programaciones'),
                            ),
                          ),
                        );
                        final download = OutlinedButton.icon(
                          key: const ValueKey('download-customers'),
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48)),
                          onPressed: _exporting ? null : _downloadCustomers,
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Descargar clientes'),
                        );
                        final actions = [
                          Expanded(child: review),
                          Expanded(child: download),
                        ];
                        if (box.maxWidth >= 372) {
                          return Row(children: [
                            actions[0],
                            const SizedBox(width: 12),
                            actions[1]
                          ]);
                        }
                        return Column(children: [
                          SizedBox(width: double.infinity, child: review),
                          const SizedBox(height: 8),
                          SizedBox(width: double.infinity, child: download),
                        ]);
                      }),
                      const SizedBox(height: 10),
                      LayoutBuilder(builder: (context, box) {
                        final search = TextField(
                          key: const ValueKey('customer-search'),
                          controller: _searchController,
                          textInputAction: TextInputAction.search,
                          onChanged: (value) => setState(() => _query = value),
                          decoration: InputDecoration(
                            hintText: 'Buscar cliente o nombre comercial',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Limpiar búsqueda',
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _query = '');
                                    },
                                    icon: const Icon(Icons.close)),
                          ),
                        );
                        final term = HgSelectField<Object?>(
                          key: ValueKey('payment-term-filter-$_selectedTerm'),
                          initialValue: terms.contains(_selectedTerm)
                              ? _selectedTerm
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Plazo de pago',
                            prefixIcon: Icon(Icons.filter_alt_outlined),
                          ),
                          items: <DropdownMenuItem<Object?>>[
                            const DropdownMenuItem(
                                value: null, child: Text('Todos los plazos')),
                            ...terms.map((value) => DropdownMenuItem<Object?>(
                                value: value,
                                child: Text(value == pendingTerm
                                    ? 'Pendiente'
                                    : '$value días'))),
                          ],
                          onChanged: (value) =>
                              setState(() => _selectedTerm = value),
                        );
                        final sort = HgSelectField<String>(
                          initialValue: _sort,
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: 'Ordenar',
                              prefixIcon: Icon(Icons.sort)),
                          items: const [
                            DropdownMenuItem(
                                value: 'recent', child: Text('Más recientes')),
                            DropdownMenuItem(
                                value: 'name', child: Text('Nombre A-Z')),
                            DropdownMenuItem(
                                value: 'debt', child: Text('Mayor deuda')),
                          ],
                          onChanged: (value) =>
                              setState(() => _sort = value ?? 'recent'),
                        );
                        if (box.maxWidth < 650) {
                          return Column(children: [
                            search,
                            const SizedBox(height: 10),
                            term,
                            const SizedBox(height: 10),
                            sort,
                          ]);
                        }
                        return Row(children: [
                          Expanded(flex: 7, child: search),
                          const SizedBox(width: 12),
                          Expanded(flex: 3, child: term),
                          const SizedBox(width: 12),
                          Expanded(flex: 3, child: sort),
                        ]);
                      }),
                      if (_query.trim().isNotEmpty || _selectedTerm != null)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _clearFilters,
                            icon: const Icon(Icons.filter_alt_off_outlined),
                            label: const Text('Limpiar filtros'),
                          ),
                        ),
                    ]),
                  );
                }
                if (values.isEmpty) {
                  return const _CustomersEmptyState(filtered: false);
                }
                if (filtered.isEmpty) {
                  return _CustomersEmptyState(
                      filtered: true, onClear: _clearFilters);
                }
                final c = filtered[index - 3];
                return _CustomerCard(
                    customer: c, onOpen: () => _openHistory(c));
              });
        },
      ));
}
  */
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction(
      {required this.icon,
      required this.label,
      required this.onTap,
      super.key});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          side: const BorderSide(color: Color(0xFF493A49)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
      );
}

class _ReferenceCustomerKpis extends StatelessWidget {
  const _ReferenceCustomerKpis({required this.customers});
  final List<BillingCustomer> customers;
  @override
  Widget build(BuildContext context) {
    final next = customers
        .where((c) =>
            c.nextCollectionDate != null &&
            !c.nextCollectionDate!.isAfter(DateUtils.dateOnly(DateTime.now())
                .add(const Duration(days: 7))))
        .length;
    final data = [
      ('Clientes activos', '${customers.length}'),
      (
        'Cartera total',
        '\$${customers.fold<double>(0, (s, c) => s + c.debt).toStringAsFixed(2)}'
      ),
      ('Clientes al día', '${customers.where((c) => c.debt <= .005).length}'),
      ('Cobros próximos', '$next')
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth < 500 ? 2 : 4;
      return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          mainAxisExtent: 76,
          children: [
            for (final item in data)
              Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                      color: context.hg.panel,
                      border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(13)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(item.$1,
                            style: TextStyle(
                                color: context.hg.mutedText, fontSize: 10)),
                        Text(item.$2,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w700))
                      ]))
          ]);
    });
  }
}

class _ReferenceDropdown<T> extends StatelessWidget {
  const _ReferenceDropdown(
      {required this.value,
      required this.items,
      required this.text,
      required this.onChanged});
  final T? value;
  final List<T?> items;
  final String Function(T?) text;
  final ValueChanged<T?> onChanged;
  @override
  Widget build(BuildContext context) => HgSelectField<T?>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 11),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(13)))),
      items: [
        for (final item in items)
          DropdownMenuItem<T?>(
              value: item,
              child: Text(text(item), overflow: TextOverflow.ellipsis))
      ],
      onChanged: onChanged);
}

class _CustomerAvatar extends StatelessWidget {
  const _CustomerAvatar({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.hg.infoBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(initials.isEmpty ? '?' : initials,
          style: TextStyle(
              color: context.hg.infoForeground, fontWeight: FontWeight.w700)),
    );
  }
}

class _ReferenceCustomerCard extends StatelessWidget {
  const _ReferenceCustomerCard({required this.customer, required this.onOpen});
  final BillingCustomer customer;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final color = customer.debt <= .005
        ? context.hg.paidBorder
        : customer.overdue
            ? context.hg.overdueBorder
            : context.hg.pendingBorder;
    final status = customer.debt <= .005
        ? 'Al día'
        : customer.overdue
            ? 'Vencido'
            : 'Por cobrar';
    final overdueSummary = customer.overdueDebt != null &&
            customer.overdueInvoiceCount != null &&
            customer.overdue
        ? '\$${customer.overdueDebt!.toStringAsFixed(2)}\n${_invoiceCountLabel(customer.overdueInvoiceCount!)}'
        : customer.overdue
            ? 'Saldo atrasado no disponible'
            : null;
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth > 820) {
        return Card(
          color: context.hg.panel,
          margin: EdgeInsets.zero,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                _CustomerAvatar(name: customer.name),
                Expanded(
                    flex: 4,
                    child: Text(customer.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14))),
                Expanded(
                    flex: 3,
                    child: Text(
                        customer.commercialName.isEmpty
                            ? 'Sin nombre comercial'
                            : customer.commercialName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: context.hg.mutedText, fontSize: 13))),
                SizedBox(
                    width: 90,
                    child: Text(
                        customer.paymentTermDays == null
                            ? 'Pendiente'
                            : '${customer.paymentTermDays} días',
                        style: const TextStyle(fontSize: 12))),
                SizedBox(
                    width: 74,
                    child: Text('${customer.invoiceCount}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13))),
                SizedBox(
                    width: 130,
                    child: Text(
                        overdueSummary ??
                            (customer.debt <= .005
                                ? 'Al día'
                                : '\$${customer.debt.toStringAsFixed(2)}\n$status'),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w700,
                            fontSize: 13))),
              ]),
            ),
          ),
        );
      }
      return Card(
        color: context.hg.panel,
        child: ListTile(
          onTap: onOpen,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          title:
              Text(customer.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              '${customer.commercialName.isEmpty ? 'Sin nombre comercial' : customer.commercialName}\n${customer.paymentTermDays == null ? 'Pendiente' : '${customer.paymentTermDays} días'}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
          trailing: overdueSummary == null
              ? Text(status,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700))
              : Text(overdueSummary,
                  textAlign: TextAlign.right,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        ),
      );
    });
  }
}

class _CustomerDetailCallbacks {
  const _CustomerDetailCallbacks({
    required this.customer,
    required this.onEditTerm,
    required this.onSchedule,
    required this.onHistory,
    required this.onHours,
    required this.onDelete,
    required this.onOpenInvoices,
  });
  final BillingCustomer customer;
  final VoidCallback onEditTerm;
  final VoidCallback? onSchedule;
  final VoidCallback onHistory, onHours, onDelete;
  final VoidCallback onOpenInvoices;
}

class _CustomerDetailSheet extends StatelessWidget {
  const _CustomerDetailSheet({required this.callbacks});
  final _CustomerDetailCallbacks callbacks;
  BillingCustomer get customer => callbacks.customer;
  VoidCallback get onEditTerm => callbacks.onEditTerm;
  VoidCallback? get onSchedule => callbacks.onSchedule;
  VoidCallback get onHistory => callbacks.onHistory;
  VoidCallback get onHours => callbacks.onHours;
  VoidCallback get onDelete => callbacks.onDelete;
  VoidCallback get onOpenInvoices => callbacks.onOpenInvoices;
  @override
  Widget build(BuildContext context) => Material(
      color: context.hg.panel,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9),
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(customer.name,
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700)),
                                Text(customer.commercialName,
                                    style: TextStyle(
                                        color: context.hg.mutedText,
                                        fontSize: 13))
                              ])),
                          IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close))
                        ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      _detailKpi(context, 'Saldo',
                          '\$${customer.debt.toStringAsFixed(2)}'),
                      const SizedBox(width: 10),
                      _detailKpi(context, 'Facturas totales',
                          '${customer.invoiceCount}',
                          onTap: onOpenInvoices)
                    ]),
                    const SizedBox(height: 10),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        key: const ValueKey('customer-payment-term-edit'),
                        onPressed: onEditTerm,
                        child: Text(
                            'Plazo de pago: ${customer.paymentTermDays ?? 'Pendiente'} días')),
                    FilledButton(
                        onPressed: onSchedule,
                        child: const Text('Programar facturas pendientes')),
                    OutlinedButton(
                        key: const ValueKey('customer-history-open'),
                        onPressed: onHistory,
                        child: const Text('Ver historial')),
                    OutlinedButton(
                        onPressed: onHours,
                        child: const Text('Horario de atención')),
                    TextButton(
                        onPressed: onDelete,
                        child: const Text('Eliminar cliente'))
                  ]))));
  Widget _detailKpi(BuildContext context, String label, String value,
          {VoidCallback? onTap}) =>
      Expanded(
          child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: context.hg.input,
                borderRadius: BorderRadius.circular(13)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: TextStyle(color: context.hg.mutedText, fontSize: 12)),
              const SizedBox(height: 3),
              Text(value,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700))
            ])),
      ));
}

class _CustomerDetailPanel extends StatelessWidget {
  const _CustomerDetailPanel({required this.callbacks});
  final _CustomerDetailCallbacks callbacks;

  @override
  Widget build(BuildContext context) => Material(
        color: context.hg.panel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 14, 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: Theme.of(context).brightness == Brightness.dark
                      ? [const Color(0xFF591530), const Color(0xFF3D1A4A)]
                      : [
                          context.hg.infoBackground,
                          context.hg.financialSurfaceVariant
                        ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(callbacks.customer.name,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text(
                          callbacks.customer.commercialName.isEmpty
                              ? 'Sin nombre comercial'
                              : callbacks.customer.commercialName,
                          style: TextStyle(
                              color: context.hg.mutedText, fontSize: 13),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    ])),
                IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close,
                        color: Theme.of(context).colorScheme.onSurface)),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        _panelKpi(context, 'Saldo',
                            '\$${callbacks.customer.debt.toStringAsFixed(2)}'),
                        const SizedBox(width: 10),
                        _panelKpi(context, 'Facturas totales',
                            '${callbacks.customer.invoiceCount}',
                            onTap: callbacks.onOpenInvoices),
                      ]),
                      const SizedBox(height: 12),
                      Text('Plazo de pago:',
                          style: TextStyle(
                              color: context.hg.mutedText,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      OutlinedButton(
                          key: const ValueKey('customer-payment-term-edit'),
                          onPressed: callbacks.onEditTerm,
                          child: Text(callbacks.customer.paymentTermDays == null
                              ? 'Pendiente'
                              : '${callbacks.customer.paymentTermDays} días')),
                      const SizedBox(height: 12),
                      FilledButton(
                          onPressed: callbacks.onSchedule,
                          child: const Text('Programar facturas pendientes')),
                      OutlinedButton(
                          key: const ValueKey('customer-history-open'),
                          onPressed: callbacks.onHistory,
                          child: const Text('Ver historial')),
                      OutlinedButton(
                          onPressed: callbacks.onHours,
                          child: const Text('Horario de atención')),
                      TextButton(
                          onPressed: callbacks.onDelete,
                          style: TextButton.styleFrom(
                              foregroundColor: context.hg.danger),
                          child: const Text('Eliminar cliente')),
                    ]),
              ),
            ),
          ],
        ),
      );

  Widget _panelKpi(BuildContext context, String label, String value,
          {VoidCallback? onTap}) =>
      Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: context.hg.input,
                borderRadius: BorderRadius.circular(13)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: TextStyle(color: context.hg.mutedText, fontSize: 12)),
              const SizedBox(height: 3),
              Text(value,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

class _BulkScheduleDialog extends StatefulWidget {
  const _BulkScheduleDialog(
      {required this.review,
      required this.preview,
      required this.onOpenCustomer});
  final BulkScheduleReview review;
  final bool preview;
  final Future<void> Function(BulkScheduleItem) onOpenCustomer;

  @override
  State<_BulkScheduleDialog> createState() => _BulkScheduleDialogState();
}

class _BulkScheduleDialogState extends State<_BulkScheduleDialog> {
  String query = '', reason = 'all';
  final selected = <String>{};
  bool selectAllConfirmed = false;

  Future<void> _toggleAll(List<BulkScheduleItem> authorizable) async {
    final refs = authorizable.map((item) => item.reference).toSet();
    final allSelected = refs.isNotEmpty && selected.containsAll(refs);
    if (allSelected) {
      setState(() => selected.removeAll(refs));
      return;
    }
    if (!selectAllConfirmed) {
      final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => HgAlertDialog(
                title: const Text('Autorizar todas las excepciones'),
                content: Text(
                    'Se seleccionar\u00e1n ${refs.length} facturas que superan la tolerancia de ${widget.review.toleranceDays} d\u00edas, tienen fechas manuales o requieren autorizaci\u00f3n especial.\n\nLas fechas todav\u00eda no se modificar\u00e1n. Podr\u00e1s revisar y desmarcar facturas antes de confirmar la actualizaci\u00f3n.\n\n\u00bfDeseas seleccionarlas?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancelar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Seleccionar todas'))
                ],
              ));
      if (confirmed != true || !mounted) return;
      selectAllConfirmed = true;
    }
    setState(() => selected.addAll(refs));
  }

  String date(DateTime? value) => value == null
      ? 'Sin programar'
      : '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
  String reasonText(String value, int tolerance) => switch (value) {
        'outside_tolerance' =>
          'La fecha difiere del plazo actual en m\u00e1s de $tolerance d\u00edas.',
        'manual_date' => 'La fecha fue definida manualmente.',
        'payment_term_missing' => 'El cliente no tiene un plazo configurado.',
        'changed_since_preview' =>
          'La informaci\u00f3n cambi\u00f3 despu\u00e9s de la revisi\u00f3n.',
        _ => 'No se pudo determinar el origen de la programaci\u00f3n.',
      };

  @override
  Widget build(BuildContext context) {
    final review = widget.review;
    final authorizable = review.authorizableItems;
    final authorizableRefs = authorizable.map((item) => item.reference).toSet();
    final selectedCount = selected.intersection(authorizableRefs).length;
    final allSelected =
        authorizableRefs.isNotEmpty && selectedCount == authorizableRefs.length;
    final partiallySelected = selectedCount > 0 && !allSelected;
    final reasons = review.reviewItems.map((item) => item.reason).toSet();
    final visible = review.reviewItems.where((item) {
      final text = '${item.customer} ${item.commercialName} ${item.reference}'
          .toLowerCase();
      return text.contains(query.trim().toLowerCase()) &&
          (reason == 'all' || item.reason == reason);
    }).toList()
      ..sort((a, b) => (b.differenceDays?.abs() ?? 0)
          .compareTo(a.differenceDays?.abs() ?? 0));
    return HgAlertDialog(
      title: Text(widget.preview
          ? 'Revisi\u00f3n de programaciones'
          : 'Actualizaci\u00f3n completada'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Facturas revisadas: ${review.count('total_reviewed')}'),
            Text('Ya correctas: ${review.count('already_correct')}'),
            Text('Listas para actualizar: ${review.count('safe_to_update')}'),
            Text('Sin recordatorio: ${review.count('missing_reminders')}'),
            Text(
                'Actualizadas autom\u00e1ticamente: ${review.count('updated')}'),
            Text('Recordatorios creados: ${review.count('created')}'),
            Text(
                'Excepciones autorizadas y actualizadas: ${review.count('authorized_updated')}'),
            Text(
                'Excepciones no autorizadas: ${review.count('unauthorized_exceptions')}'),
            Text(
                'Requieren revisi\u00f3n manual: ${review.count('manual_review')}'),
            Text(
                'Cambiaron durante el proceso: ${review.count('changed_since_preview')}'),
            Text(
                'Sin plazo configurado: ${review.count('missing_payment_term')}'),
            Text(
                'Clientes con plazo cero: ${review.count('zero_term_customers')}'),
            Text(
                'Facturas ignoradas por plazo cero: ${review.count('zero_term_invoices')}'),
            Text('Errores: ${review.count('errors')}'),
            const SizedBox(height: 12),
            const Text(
                'Se actualizar\u00e1n las programaciones seguras y las excepciones seleccionadas expresamente. Las excepciones no seleccionadas, los clientes con plazo cero y los clientes sin plazo no ser\u00e1n modificados.'),
            if (review.count('zero_term_invoices') > 0)
              const Text(
                  'Las facturas de clientes con plazo de 0 d\u00edas fueron ignoradas y no se modificaron.'),
            if (review.reviewItems.isNotEmpty) ...[
              const Divider(height: 28),
              const Text('Facturas para revisi\u00f3n manual',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              TextField(
                  key: const ValueKey('bulk-review-search'),
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Buscar cliente o factura'),
                  onChanged: (value) => setState(() => query = value)),
              HgSelectButton<String>(
                  isExpanded: true,
                  value: reason,
                  items: [
                    const DropdownMenuItem(
                        value: 'all', child: Text('Todos los motivos')),
                    ...reasons.map((value) => DropdownMenuItem(
                        value: value,
                        child: Text(reasonText(value, review.toleranceDays))))
                  ],
                  onChanged: (value) =>
                      setState(() => reason = value ?? 'all')),
              LayoutBuilder(builder: (context, box) {
                final status = selectedCount == 0
                    ? '0 seleccionadas'
                    : allSelected
                        ? '$selectedCount seleccionadas'
                        : '$selectedCount de ${authorizable.length} seleccionadas';
                return Semantics(
                    label: allSelected
                        ? 'Deseleccionar todas las facturas autorizables. $status'
                        : 'Seleccionar todas las facturas autorizables. $status',
                    child: CheckboxListTile(
                        key: const ValueKey('select-all-bulk-exceptions'),
                        tristate: true,
                        value: partiallySelected ? null : allSelected,
                        onChanged: authorizable.isEmpty
                            ? null
                            : (_) => _toggleAll(authorizable),
                        title: Text(box.maxWidth < 500
                            ? 'Seleccionar todas (${authorizable.length})'
                            : 'Seleccionar todas las facturas autorizables (${authorizable.length})'),
                        subtitle: Text(status),
                        controlAffinity: ListTileControlAffinity.leading));
              }),
              SizedBox(
                height: 300,
                child: ListView(
                    key: const ValueKey('bulk-exceptions-list'),
                    children: [
                      for (final item in visible)
                        Card(
                            child: ExpansionTile(
                          title: Row(children: [
                            Semantics(
                                label:
                                    'Autorizar reprogramaci\u00f3n de factura ${item.reference}',
                                child: Checkbox(
                                    key:
                                        ValueKey('authorize-${item.reference}'),
                                    value: selected.contains(item.reference),
                                    onChanged: item.classification ==
                                            'manual_review'
                                        ? (value) => setState(() => value ==
                                                true
                                            ? selected.add(item.reference)
                                            : selected.remove(item.reference))
                                        : null)),
                            Expanded(child: Text('Factura ${item.reference}'))
                          ]),
                          subtitle:
                              Text('${item.customer}\n${item.commercialName}'),
                          children: [
                            ListTile(
                              title: Text(
                                  'Fecha de factura: ${date(item.invoiceDate)}\nPlazo actual: ${item.termDays == null ? 'Pendiente' : '${item.termDays} d\u00edas'}\nFecha programada: ${date(item.currentDate)}\nFecha calculada: ${date(item.expectedDate)}\nDiferencia: ${item.differenceDays ?? 0} d\u00edas\nFuente: ${item.dateSource ?? 'Sin fuente'}\nSaldo: \$${item.balance.toStringAsFixed(2)}'),
                              subtitle: Text(reasonText(
                                  item.reason, review.toleranceDays)),
                              trailing: TextButton(
                                  onPressed: () => widget.onOpenCustomer(item),
                                  child: const Text('Abrir historial')),
                            )
                          ],
                        ))
                    ]),
              ),
              Text('${review.count('safe_to_update')} seguras + '
                  '$selectedCount autorizadas')
            ]
          ]),
        ),
      ),
      actions: widget.preview
          ? [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, selected),
                  child: const Text('Actualizar seguras y autorizadas'))
            ]
          : [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cerrar'))
            ],
    );
  }
}

class _CustomersEmptyState extends StatelessWidget {
  const _CustomersEmptyState({required this.filtered, this.onClear});
  final bool filtered;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
        child: Column(children: [
          Icon(filtered ? Icons.search_off : Icons.groups_outlined, size: 44),
          const SizedBox(height: 12),
          Text(
              filtered
                  ? 'No se encontraron clientes'
                  : 'La organización todavía no tiene clientes',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(
              filtered
                  ? 'Prueba con otro nombre, nombre comercial o plazo de pago.'
                  : 'Los clientes aparecerán aquí cuando estén disponibles.',
              textAlign: TextAlign.center),
          if (filtered) ...[
            const SizedBox(height: 12),
            TextButton(
                onPressed: onClear, child: const Text('Limpiar filtros')),
          ],
        ]),
      );
}

class _PaymentTermDialog extends StatefulWidget {
  const _PaymentTermDialog({required this.customer});
  final BillingCustomer customer;
  @override
  State<_PaymentTermDialog> createState() => _PaymentTermDialogState();
}

class _PaymentTermDialogState extends State<_PaymentTermDialog> {
  late final TextEditingController controller = TextEditingController(
      text: widget.customer.paymentTermDays?.toString() ?? '');
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HgDialogShell(
      title: 'Plazo habitual de pago',
      subtitle: widget.customer.name,
      icon: Icons.calendar_month_outlined,
      maxWidth: 460,
      onClose: () => Navigator.pop(context),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: () {
              final value = parsePaymentTerm(controller.text);
              if (value != null) Navigator.pop(context, value);
            },
            child: const Text('Continuar'))
      ]),
      child: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
              labelText: 'Plazo habitual en días',
              helperText: 'Usa 0 para pago el mismo día.')));
}

class _OperationDialog extends StatefulWidget {
  const _OperationDialog(
      {required this.title,
      required this.body,
      required this.customer,
      required this.confirmLabel,
      required this.operation,
      this.destructive = false});
  final String title, body, confirmLabel;
  final BillingCustomer customer;
  final Future<void> Function() operation;
  final bool destructive;
  @override
  State<_OperationDialog> createState() => _OperationDialogState();
}

class _OperationDialogState extends State<_OperationDialog> {
  bool loading = false;
  String? error;
  Future<void> confirm() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await widget.operation();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'No se pudo completar la operación. Inténtalo nuevamente.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => HgDialogShell(
      title: widget.title,
      subtitle: widget.destructive
          ? 'Confirmación necesaria'
          : 'Revisa antes de continuar',
      icon: widget.destructive
          ? Icons.warning_amber_outlined
          : Icons.help_outline,
      maxWidth: 520,
      onClose: loading ? null : () => Navigator.pop(context, false),
      footer: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        TextButton(
            autofocus: true,
            onPressed: loading ? null : () => Navigator.pop(context, false),
            child: const Text('Cancelar')),
        FilledButton(
            style: widget.destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error)
                : null,
            onPressed: loading ? null : confirm,
            child: loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(widget.confirmLabel))
      ]),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Text(widget.body),
                  const SizedBox(height: 16),
                  const Text('Cliente:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(widget.customer.name),
                  const SizedBox(height: 8),
                  const Text('Nombre comercial:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(widget.customer.commercialName.isEmpty
                      ? 'Sin nombre comercial'
                      : widget.customer.commercialName),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error))
                  ]
                ])),
          ]));
}
