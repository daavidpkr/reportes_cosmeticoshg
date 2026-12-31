import 'package:flutter/material.dart';

import '../../models/fila_venta.dart';
import '../../theme/hg_theme.dart';
import '../../widgets/hg_dialog_tokens.dart';

class ReportAdditionalPaymentsDialog extends StatefulWidget {
  const ReportAdditionalPaymentsDialog({
    required this.row,
    required this.onEdit,
    required this.onAdd,
    super.key,
  });

  final FilaVenta row;
  final Future<void> Function(int index) onEdit;
  final Future<void> Function() onAdd;

  @override
  State<ReportAdditionalPaymentsDialog> createState() =>
      _ReportAdditionalPaymentsDialogState();
}

class _ReportAdditionalPaymentsDialogState
    extends State<ReportAdditionalPaymentsDialog> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final extras =
        row.abonos.length > 2 ? row.abonos.sublist(2) : const <Abono>[];
    final total = extras.fold<double>(0, (sum, payment) => sum + payment.valor);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: HgDialogTokens.panel(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: HgDialogTokens.border(context)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 700),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _header(context, row),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: extras.isEmpty
                  ? _empty(context)
                  : Column(children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: context.hg.paidBackground,
                          border: Border.all(color: context.hg.paidBorder),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('${extras.length} abonos adicionales'),
                            Text('\$${total.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (var offset = 0;
                          offset < extras.length;
                          offset++) ...[
                        _paymentCard(context, offset + 2, extras[offset]),
                        if (offset < extras.length - 1)
                          const SizedBox(height: 9),
                      ],
                    ]),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: BoxDecoration(
                border: Border(
                    top: BorderSide(color: HgDialogTokens.border(context)))),
            child: Row(children: [
              const Spacer(),
              TextButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: const Text('Cerrar')),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _busy || row.anulada || row.saldo <= .005
                    ? null
                    : () => _run(widget.onAdd),
                style: FilledButton.styleFrom(
                    backgroundColor: HgDialogTokens.burgundy(context),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13)),
                    minimumSize: const Size(0, 46)),
                child: const Text('+ Añadir abono'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _header(BuildContext context, FilaVenta row) => Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 14, 18),
        decoration: BoxDecoration(
          gradient:
              LinearGradient(colors: [context.hg.infoBorder, context.hg.plum]),
        ),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Abonos adicionales',
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                    'Factura ${row.numeroFactura.isEmpty ? row.referencia : row.numeroFactura} · ${row.cliente}',
                    style: TextStyle(
                        color: HgDialogTokens.muted(context), fontSize: 13),
                    overflow: TextOverflow.ellipsis),
              ])),
          IconButton(
              onPressed: () => Navigator.pop(context),
              tooltip: 'Cerrar',
              icon: const Icon(Icons.close)),
        ]),
      );

  Widget _paymentCard(BuildContext context, int index, Abono payment) =>
      InkWell(
        onTap: _busy || widget.row.anulada
            ? null
            : () => _run(() => widget.onEdit(index)),
        borderRadius: BorderRadius.circular(15),
        child: Ink(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
              color: HgDialogTokens.input(context),
              border: Border.all(color: HgDialogTokens.border(context)),
              borderRadius: BorderRadius.circular(15)),
          child: Row(children: [
            Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: context.hg.infoBackground,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.hg.gold)),
                child: Text('$index',
                    style: const TextStyle(fontWeight: FontWeight.w800))),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Abono $index',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                      payment.numeroRecibo == null
                          ? 'Sin número de recibo (registro histórico)'
                          : 'Recibo ${payment.numeroRecibo}',
                      style: TextStyle(
                          color: HgDialogTokens.muted(context), fontSize: 12)),
                  Text(
                      payment.comentario.trim().isEmpty
                          ? 'Sin comentario'
                          : payment.comentario,
                      style: TextStyle(
                          color: HgDialogTokens.muted(context), fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('\$${payment.valor.toStringAsFixed(2)}',
                  style: TextStyle(
                      color: context.hg.paidForeground,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
              Text('Editar ›',
                  style: TextStyle(
                      color: HgDialogTokens.accent(context), fontSize: 12))
            ]),
          ]),
        ),
      );

  Widget _empty(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 14),
        decoration: BoxDecoration(
            border: Border.all(
                color: HgDialogTokens.border(context),
                style: BorderStyle.solid),
            borderRadius: BorderRadius.circular(15)),
        child: Text('No hay abonos adicionales en esta fila.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: HgDialogTokens.muted(context), fontSize: 13.5)),
      );
}
