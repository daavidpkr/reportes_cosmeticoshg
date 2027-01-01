// ignore_for_file: curly_braces_in_flow_control_structures

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/payment_calendar_entry.dart';
import '../../../services/payment_calendar_repository.dart';
import '../../../theme/hg_theme.dart';
import '../widgets/pending_invoice_card.dart';

Future<String?> showScheduleInvoiceDialog(
  BuildContext context, {
  required DateTime day,
  required CalendarInvoiceSchedulingDataSource repository,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _ScheduleInvoiceDialog(day: day, repository: repository),
    );

class _ScheduleInvoiceDialog extends StatefulWidget {
  const _ScheduleInvoiceDialog({required this.day, required this.repository});
  final DateTime day;
  final CalendarInvoiceSchedulingDataSource repository;

  @override
  State<_ScheduleInvoiceDialog> createState() => _ScheduleInvoiceDialogState();
}

class _ScheduleInvoiceDialogState extends State<_ScheduleInvoiceDialog> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<SchedulableInvoice> _invoices = const [];
  SchedulableInvoice? _selected;
  bool _loading = true;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _changed(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _load);
  }

  Future<void> _load() async {
    final generation = ++_generation;
    if (mounted)
      setState(() {
        _loading = true;
        _error = null;
      });
    try {
      final result =
          await widget.repository.searchSchedulableInvoices(_search.text);
      if (!mounted || generation != _generation) return;
      setState(() {
        _invoices = result;
        if (_selected != null &&
            !result.any((e) => e.facturaId == _selected!.facturaId)) {
          _selected = null;
        }
      });
    } catch (_) {
      if (mounted && generation == _generation)
        setState(
            () => _error = 'No se pudieron buscar las facturas pendientes.');
    } finally {
      if (mounted && generation == _generation)
        setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        backgroundColor: context.hg.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 720),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _header(context),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: TextField(
                key: const ValueKey('schedule-invoice-search'),
                controller: _search,
                autofocus: true,
                onChanged: _changed,
                style:
                    TextStyle(color: Theme.of(context).colorScheme.onSurface),
                decoration: const InputDecoration(
                  hintText: 'Buscar factura o cliente',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Flexible(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                    child: _content())),
            _footer(),
          ]),
        ),
      );

  Widget _header(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
        decoration: BoxDecoration(
            gradient: LinearGradient(
                colors: Theme.of(context).brightness == Brightness.dark
                    ? const [Color(0xFF591530), Color(0xFF3D1A4A)]
                    : [
                        context.hg.infoBackground,
                        context.hg.financialSurfaceVariant
                      ]),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(21))),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('Programar factura',
                    style:
                        TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                Text(_longDate(widget.day),
                    style: const TextStyle(
                        color: Color(0xFFE4D5E2), fontSize: 13)),
              ])),
          IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close)),
        ]),
      );

  Widget _content() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null)
      return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_error!, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        FilledButton.tonal(onPressed: _load, child: const Text('Reintentar'))
      ]));
    if (_invoices.isEmpty)
      return const Center(
          child: Text(
              'No hay facturas pendientes elegibles.\nLas facturas anuladas, pagadas o sin plazo no se pueden programar.',
              textAlign: TextAlign.center));
    return ListView.separated(
      key: const ValueKey('schedule-invoice-list'),
      itemCount: _invoices.length,
      separatorBuilder: (_, __) => const SizedBox(height: 9),
      itemBuilder: (_, index) {
        final invoice = _invoices[index];
        final selected = _selected?.facturaId == invoice.facturaId;
        return InkWell(
          key: ValueKey('schedulable-${invoice.facturaId}'),
          borderRadius: BorderRadius.circular(15),
          onTap: () => setState(() => _selected = invoice),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF3A2133)
                    : const Color(0xFF2D232E),
                border: Border.all(
                    color: selected
                        ? const Color(0xFFC9A24C)
                        : const Color(0xFF493A49),
                    width: selected ? 1.5 : 1),
                borderRadius: BorderRadius.circular(15)),
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? const Color(0xFF3D1A4A)
                          : Colors.transparent,
                      border: Border.all(
                          color: selected
                              ? const Color(0xFFC9A24C)
                              : const Color(0xFF81747F),
                          width: selected ? 6 : 2))),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(invoice.cliente,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis),
                    if (invoice.nombreComercial.isNotEmpty)
                      Text(invoice.nombreComercial,
                          style: const TextStyle(
                              color: Color(0xFFBBAFBA), fontSize: 12),
                          overflow: TextOverflow.ellipsis),
                    Text(
                        'REF. ${visibleInvoiceReference(invoice.facturaId)} · Factura ${invoice.invoiceNumber}',
                        style: const TextStyle(
                            color: Color(0xFFBBAFBA), fontSize: 12),
                        overflow: TextOverflow.ellipsis),
                    if (invoice.reminderDate != null)
                      Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                              color: const Color(0xFF173142),
                              border:
                                  Border.all(color: const Color(0xFF00B7FF)),
                              borderRadius: BorderRadius.circular(7)),
                          child: Text(
                              'Ya programada: ${calendarDate(invoice.reminderDate!)}',
                              style: const TextStyle(fontSize: 11.5))),
                  ])),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                const Text('Saldo',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text('\$${invoice.balance.toStringAsFixed(2)}',
                    style: const TextStyle(
                        color: Color(0xFFF0CF85),
                        fontSize: 16,
                        fontWeight: FontWeight.w800))
              ]),
            ]),
          ),
        );
      },
    );
  }

  Widget _footer() => LayoutBuilder(builder: (context, constraints) {
        final message = Text(
            _selected == null
                ? 'Elige una factura.'
                : _selected!.reminderDate != null
                    ? 'Ahora está programada para el ${calendarDate(_selected!.reminderDate!)}.'
                    : '${_selected!.cliente} · \$${_selected!.balance.toStringAsFixed(2)}',
            style: const TextStyle(color: Color(0xFFBBAFBA), fontSize: 13));
        final actions = Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          const SizedBox(width: 10),
          FilledButton(
              onPressed: _selected == null
                  ? null
                  : () => Navigator.pop(context, _selected!.facturaId),
              child: Text(_selected?.reminderDate != null
                  ? 'Programar en este día'
                  : 'Programar')),
        ]);
        final mobileActions = Row(children: [
          Expanded(child: actions.children[0]),
          const SizedBox(width: 6),
          Expanded(child: actions.children[2]),
        ]);
        return Container(
            padding: const EdgeInsets.fromLTRB(20, 13, 20, 13),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF493A49)))),
            child: constraints.maxWidth < 500
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        message,
                        const SizedBox(height: 8),
                        mobileActions
                      ])
                : Row(children: [Expanded(child: message), actions]));
      });

  String _longDate(DateTime date) {
    const weekdays = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo'
    ];
    const months = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre'
    ];
    return '${weekdays[date.weekday - 1]} ${date.day} de ${months[date.month - 1]} de ${date.year}';
  }
}
