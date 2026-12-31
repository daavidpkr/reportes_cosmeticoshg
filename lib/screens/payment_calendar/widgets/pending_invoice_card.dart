import 'package:flutter/material.dart';

import '../../../models/payment_calendar_entry.dart';
import '../../../models/fila_venta.dart';
import '../../../models/invoice_status.dart';
import '../../../theme/hg_theme.dart';

String calendarDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

String visibleInvoiceReference(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return trimmed;
  final withoutLeadingZeroes = trimmed.replaceFirst(RegExp(r'^0+'), '');
  return withoutLeadingZeroes.isEmpty ? '0' : withoutLeadingZeroes;
}

class PendingInvoiceCard extends StatelessWidget {
  const PendingInvoiceCard(
      {required this.entry,
      required this.onEdit,
      required this.onHistory,
      this.onOpenDetail,
      this.onPayment,
      this.onPaid,
      this.highlighted = false,
      super.key});
  final PaymentCalendarEntry entry;
  final VoidCallback? onEdit;
  final VoidCallback? onHistory;
  final VoidCallback? onOpenDetail;
  final VoidCallback? onPayment, onPaid;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final status = invoiceStatusFromValues(
      cancelled: false,
      paid: entry.balance <= .005,
      balance: entry.balance,
      hasPayments: entry.balance <= .005,
      dueDate: entry.reminderDate,
    );
    final overdue = entry.reminderDate.isBefore(fechaActualEcuador());
    final colors = context.hg;
    final accent = highlighted
        ? colors.infoBorder
        : status == InvoiceStatus.paid
            ? colors.paidBorder
            : overdue
                ? colors.overdueBorder
                : colors.pendingBorder;
    final background = highlighted
        ? colors.infoBackground
        : status == InvoiceStatus.paid
            ? colors.paidBackground
            : overdue
                ? colors.overdueBackground
                : colors.panel;
    final foreground = status == InvoiceStatus.paid
        ? colors.paidForeground
        : overdue
            ? colors.overdueForeground
            : highlighted
                ? colors.infoForeground
                : colors.pendingForeground;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent.withValues(alpha: .75)),
      ),
      child: InkWell(
        onTap: onOpenDetail,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.cliente,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    if (entry.nombreComercial.trim().isNotEmpty)
                      Text(entry.nombreComercial,
                          style:
                              TextStyle(color: colors.mutedText, fontSize: 12)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                    color: background,
                    border: Border.all(color: accent),
                    borderRadius: BorderRadius.circular(99)),
                child: Text(
                  status == InvoiceStatus.paid
                      ? 'Pagada'
                      : overdue
                          ? 'Vencida'
                          : 'Pendiente',
                  style: TextStyle(
                      color: foreground,
                      fontSize: 11,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ]),
            Row(children: [
              const Expanded(
                  child:
                      Text('Saldo pendiente', style: TextStyle(fontSize: 12))),
              Flexible(
                  child: Text('\$${entry.balance.toStringAsFixed(2)}',
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w700))),
            ]),
            const Divider(height: 16),
            Row(children: [
              Expanded(
                  child: _line(
                      'Factura',
                      visibleInvoiceReference(entry.invoiceNumber.isEmpty
                          ? entry.facturaId
                          : entry.invoiceNumber))),
              Expanded(
                  child: _line(
                      'Fecha de factura', calendarDate(entry.invoiceDate))),
            ]),
            _line('Comentario',
                entry.comment.isEmpty ? 'Sin comentario' : entry.comment),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, constraints) {
              // Four icon buttons need roughly 145 logical pixels each.
              final wide = constraints.maxWidth >= 580;
              final buttons = <Widget>[];
              if (entry.balance > .005) {
                buttons.add(_action('Registrar abono', 'Abono',
                    Icons.payments_outlined, onPayment));
                buttons.add(_action('Reprogramar factura', 'Reprogramar',
                    Icons.event_repeat_outlined, onEdit));
                buttons.add(_action('Marcar como pagada', 'Marcar pagada',
                    Icons.task_alt, onPaid,
                    filled: true));
              }
              buttons.add(_action('Ver historial del cliente', 'Historial',
                  Icons.history, onHistory));
              if (wide) {
                return Row(
                    key: const ValueKey('invoice-actions-row'),
                    children: [
                      for (var i = 0; i < buttons.length; i++) ...[
                        Expanded(child: buttons[i]),
                        if (i < buttons.length - 1) const SizedBox(width: 5),
                      ],
                    ]);
              }
              final primary = entry.balance > .005 && buttons.length >= 3
                  ? <Widget>[buttons[2]]
                  : const <Widget>[];
              final secondary = entry.balance > .005
                  ? <Widget>[buttons[0], buttons[1], buttons[3]]
                  : <Widget>[buttons[0]];
              return Column(
                key: const ValueKey('invoice-actions-grid'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (primary.isNotEmpty) primary.first,
                  if (primary.isNotEmpty && secondary.isNotEmpty)
                    const SizedBox(height: 8),
                  if (secondary.isNotEmpty)
                    Row(
                      children: [
                        for (var i = 0; i < secondary.length; i++) ...[
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: secondary[i],
                            ),
                          ),
                          if (i < secondary.length - 1)
                            const SizedBox(width: 8),
                        ],
                      ],
                    ),
                ],
              );
            }),
          ]),
        ),
      ),
    );
  }

  Widget _line(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text.rich(TextSpan(children: [
        TextSpan(
            text: '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        TextSpan(text: value.trim().isEmpty ? 'Sin registrar' : value)
      ])));

  Widget _action(
      String tooltip, String label, IconData icon, VoidCallback? callback,
      {bool filled = false}) {
    final compactStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 30)),
      fixedSize: const WidgetStatePropertyAll(Size.fromHeight(30)),
      padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 7, vertical: 0)),
      visualDensity: VisualDensity.standard,
      textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
      shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(999))),
    );
    final compactChild = filled
        ? FilledButton.icon(
            onPressed: callback,
            style: compactStyle,
            icon: Icon(icon, size: 14),
            label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis))
        : OutlinedButton.icon(
            onPressed: callback,
            style: compactStyle,
            icon: Icon(icon, size: 14),
            label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis));
    return Semantics(
        label: tooltip,
        button: true,
        child: Tooltip(message: tooltip, child: compactChild));
  }
}
