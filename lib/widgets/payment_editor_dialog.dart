import 'package:flutter/material.dart';

import '../models/fila_venta.dart';

enum PaymentEditorAction { save, delete }

class PaymentEditorResult {
  const PaymentEditorResult.save(this.payment)
      : action = PaymentEditorAction.save;

  const PaymentEditorResult.delete()
      : action = PaymentEditorAction.delete,
        payment = null;

  final PaymentEditorAction action;
  final Abono? payment;
}

Future<PaymentEditorResult?> showPaymentEditorDialog({
  required BuildContext context,
  required String title,
  required Abono initialPayment,
  required double availableBalance,
  bool initialFullPayment = false,
  bool lockFullPayment = false,
  bool fullPaymentEnabled = true,
  bool allowDelete = false,
  String invoiceLabel = '',
  String deleteSemanticLabel = 'Eliminar pago',
  bool defaultDateToToday = false,
}) async {
  final amountController = TextEditingController(
    text: initialPayment.valor == 0
        ? ''
        : initialPayment.valor.toStringAsFixed(2),
  );
  final receiptController = TextEditingController(
    text: initialPayment.numeroRecibo?.toString() ?? '',
  );
  final commentController = TextEditingController(
    text: initialPayment.comentario,
  );
  final formKey = GlobalKey<FormState>();
  DateTime? paymentDate = initialPayment.fecha ??
      (defaultDateToToday ? fechaActualEcuador() : null);
  var fullPayment = initialFullPayment || lockFullPayment;
  String? paymentMethod = initialPayment.metodoPago;
  if (fullPayment && availableBalance > .005) {
    amountController.text = availableBalance.toStringAsFixed(2);
  }

  final result = await showDialog<PaymentEditorResult>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 14, 10),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
        actionsPadding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        title: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ABONO DE FACTURA',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w900,
                            color: Theme.of(context).colorScheme.primary,
                          )),
                  const SizedBox(height: 4),
                  Text(title),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (invoiceLabel.trim().isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: .45),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(invoiceLabel,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    key: const ValueKey('payment-amount'),
                    controller: amountController,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    readOnly: fullPayment,
                    onChanged: (value) {
                      final amount =
                          double.tryParse(value.replaceAll(',', '.'));
                      if (fullPayment &&
                          (amount == null ||
                              (amount - availableBalance).abs() > .005)) {
                        update(() => fullPayment = false);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Valor del abono',
                      prefixText: '\$ ',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final message = validarValorAbono(value ?? '');
                      if (message != null) return message;
                      final amount =
                          double.parse(value!.trim().replaceAll(',', '.'));
                      if (amount > availableBalance + .005) {
                        return 'El valor no puede superar el saldo pendiente.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      key: const ValueKey('use-full-balance'),
                      onPressed: fullPaymentEnabled &&
                              !lockFullPayment &&
                              availableBalance > .005
                          ? () => update(() {
                                if (fullPayment) {
                                  fullPayment = false;
                                  amountController.clear();
                                } else {
                                  fullPayment = true;
                                  amountController.text =
                                      availableBalance.toStringAsFixed(2);
                                }
                              })
                          : null,
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(fullPayment
                          ? 'Quitar saldo completo'
                          : 'Usar saldo completo'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('payment-receipt'),
                    controller: receiptController,
                    keyboardType: TextInputType.number,
                    validator: (value) => validarNumeroRecibo(value ?? ''),
                    decoration: const InputDecoration(
                      labelText: 'Número de recibo (opcional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  StatefulBuilder(
                    builder: (context, updateDate) => SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const ValueKey('payment-date'),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: paymentDate ?? fechaActualEcuador(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            helpText: 'Fecha del abono',
                          );
                          if (picked != null) {
                            updateDate(() => paymentDate = DateTime(
                                picked.year, picked.month, picked.day));
                          }
                        },
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(paymentDate == null
                            ? 'Fecha del abono: No disponible'
                            : 'Fecha del abono: ${_formatDate(paymentDate!)}'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('MÃ©todo de pago',
                        style: Theme.of(context).textTheme.labelLarge),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final method in const [
                        'transferencia',
                        'efectivo',
                        'cheque',
                      ])
                        ChoiceChip(
                          key: ValueKey('payment-method-$method'),
                          label: Text(etiquetaMetodoPago(method)),
                          selected: paymentMethod == method,
                          onSelected: (_) =>
                              update(() => paymentMethod = method),
                        ),
                    ],
                  ),
                  if (paymentMethod == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Selecciona un mÃ©todo de pago.',
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      ),
                    ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('payment-comment'),
                    controller: commentController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Comentario',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          if (allowDelete && initialPayment.valor > 0)
            Semantics(
              label: deleteSemanticLabel,
              button: true,
              child: Tooltip(
                message: 'Eliminar abono',
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () {
                    Navigator.pop(
                      context,
                      const PaymentEditorResult.delete(),
                    );
                    /* final confirmed = await showDialog<bool>(
                      context: context,
                      barrierDismissible: false,
                      builder: (context) => AlertDialog(
                        title: const Text('Eliminar abono'),
                        content: Text(
                          'Se eliminará el abono de '
                          '\$${initialPayment.valor.toStringAsFixed(2)}'
                          '${invoiceLabel.trim().isEmpty ? '' : ' de la factura $invoiceLabel'}.\n\n'
                          'El saldo pendiente aumentará nuevamente y los '
                          'totales de cobros serán recalculados.\n\n'
                          '¿Deseas continuar?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Volver'),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  Theme.of(context).colorScheme.error,
                            ),
                            onPressed: () => Navigator.pop(context, true),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Eliminar abono'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true && context.mounted) {
                      Navigator.pop(
                        context,
                        const PaymentEditorResult.delete(),
                      );
                    } */
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Eliminar abono'),
                ),
              ),
            ),
          FilledButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              if (!metodosPagoPermitidos.contains(paymentMethod)) {
                update(() {});
                return;
              }
              Navigator.pop(
                context,
                PaymentEditorResult.save(
                  Abono(
                    valor: double.tryParse(
                          amountController.text.replaceAll(',', '.'),
                        ) ??
                        0,
                    numeroRecibo: receiptController.text.trim().isEmpty
                        ? null
                        : int.parse(receiptController.text.trim()),
                    comentario: commentController.text.trim(),
                    fecha: paymentDate,
                    metodoPago: paymentMethod,
                  ),
                ),
              );
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );

  await Future<void>.delayed(kThemeAnimationDuration);
  amountController.dispose();
  receiptController.dispose();
  commentController.dispose();
  return result;
}

String _formatDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
