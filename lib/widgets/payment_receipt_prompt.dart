import 'package:flutter/material.dart';

import '../models/fila_venta.dart';
import '../services/payment_receipt_png_service.dart';
import 'hg_dialog_tokens.dart';

Future<void> showPaymentReceiptPrompt(
  BuildContext context,
  FilaVenta invoice, {
  PaymentReceiptPngService? service,
  int? paymentIndex,
}) async {
  if (!context.mounted) return;
  var sharing = false;
  String? error;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: HgDialogTokens.panel(context),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: HgDialogTokens.border(context))),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                  width: 78,
                  height: 78,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: const Color(0xFF2F3F34),
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: const Color(0xFF00E676), width: 3)),
                  child: const Icon(Icons.check,
                      color: Color(0xFF00E676), size: 42)),
              const SizedBox(height: 16),
              Text(
                  paymentIndex == null
                      ? 'Factura pagada completamente'
                      : 'Comprobante de abono hist\u00f3rico',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              Text('¿Quieres compartir el comprobante de pago?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: HgDialogTokens.muted(context), fontSize: 14)),
              const SizedBox(height: 16),
              _summary(context, invoice),
              if (sharing) ...[
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: HgDialogTokens.accent(context))),
                  const SizedBox(width: 10),
                  const Text('Generando comprobante...'),
                ]),
              ],
              if (error != null) ...[
                const SizedBox(height: 14),
                Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                        color: const Color(0xFF4B2632),
                        border: Border.all(color: const Color(0xFFE17A91)),
                        borderRadius: BorderRadius.circular(12)),
                    child: Text(error!,
                        style: const TextStyle(
                            color: Color(0xFFFFD5DD), fontSize: 13))),
              ],
              const SizedBox(height: 16),
              SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('receipt-prompt-share'),
                    onPressed: sharing
                        ? null
                        : () async {
                            setState(() {
                              sharing = true;
                              error = null;
                            });
                            final receiptService =
                                service ?? PaymentReceiptPngService();
                            final result = paymentIndex == null
                                ? await receiptService.share(invoice, context)
                                : await receiptService.shareIndividual(
                                    invoice, paymentIndex, context);
                            if (!context.mounted) return;
                            if (result == PaymentReceiptShareStatus.failed) {
                              setState(() {
                                sharing = false;
                                error =
                                    'No se pudo generar el comprobante. Puedes reintentarlo.';
                              });
                              return;
                            }
                            Navigator.pop(dialogContext);
                          },
                    style: FilledButton.styleFrom(
                        backgroundColor: HgDialogTokens.burgundy(context),
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13))),
                    icon: const Icon(Icons.ios_share_outlined),
                    label: const Text('Compartir comprobante'),
                  )),
              TextButton(
                  key: const ValueKey('receipt-prompt-dismiss'),
                  onPressed:
                      sharing ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Ahora no')),
            ]),
          ),
        ),
      ),
    ),
  );
}

Widget _summary(BuildContext context, FilaVenta invoice) {
  final reference = invoice.numeroFactura.trim().isEmpty
      ? invoice.referencia
      : invoice.numeroFactura;
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    decoration: BoxDecoration(
        color: HgDialogTokens.input(context),
        border: Border.all(color: HgDialogTokens.border(context)),
        borderRadius: BorderRadius.circular(15)),
    child: Column(children: [
      _line(context, 'Factura', reference),
      _line(context, 'Cliente',
          invoice.cliente.isEmpty ? 'Sin registrar' : invoice.cliente),
      _line(context, 'Total pagado',
          '\$${invoice.totalAbonos.toStringAsFixed(2)}',
          last: true),
    ]),
  );
}

Widget _line(BuildContext context, String label, String value,
        {bool last = false}) =>
    Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
          border: last
              ? null
              : Border(
                  bottom: BorderSide(color: HgDialogTokens.border(context)))),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label,
            style: TextStyle(
                color: HgDialogTokens.muted(context), fontSize: 13.5)),
        Flexible(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 13.5))),
      ]),
    );
