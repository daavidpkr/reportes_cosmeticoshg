import 'package:flutter/material.dart';

import '../models/fila_venta.dart';
import '../services/payment_receipt_png_service.dart';

Future<void> showPaymentReceiptPrompt(
  BuildContext context,
  FilaVenta invoice, {
  PaymentReceiptPngService? service,
}) async {
  if (!context.mounted) return;
  var sharing = false;
  String? error;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Factura pagada completamente'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('¿Quieres compartir el comprobante de pago?'),
            if (sharing) ...[
              const SizedBox(height: 18),
              const Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text('Generando comprobante...'),
                ],
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: 14),
              Text(error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('receipt-prompt-dismiss'),
            onPressed: sharing ? null : () => Navigator.pop(dialogContext),
            child: const Text('Ahora no'),
          ),
          FilledButton.icon(
            key: const ValueKey('receipt-prompt-share'),
            onPressed: sharing
                ? null
                : () async {
                    setState(() {
                      sharing = true;
                      error = null;
                    });
                    final result = await (service ?? PaymentReceiptPngService())
                        .share(invoice, context);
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
            icon: const Icon(Icons.ios_share_outlined),
            label: const Text('Compartir comprobante'),
          ),
        ],
      ),
    ),
  );
}
