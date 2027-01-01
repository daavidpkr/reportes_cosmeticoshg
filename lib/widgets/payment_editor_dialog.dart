import 'package:flutter/material.dart';

import '../models/fila_venta.dart';
import 'hg_dialog_tokens.dart';

enum PaymentEditorAction { save, delete }

Widget _responsivePaymentField({
  required String label,
  required Widget field,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final horizontal = constraints.maxWidth >= 430;
      final labelWidget = Text(
        '$label:',
        style: Theme.of(context).textTheme.labelLarge,
      );

      if (horizontal) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(width: 170, child: labelWidget),
            const SizedBox(width: 12),
            Expanded(child: field),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          labelWidget,
          const SizedBox(height: 8),
          field,
        ],
      );
    },
  );
}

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
  DateTime Function() todayInEcuador = fechaActualEcuador,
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
  final checkNumberController = TextEditingController(
    text: initialPayment.numeroCheque ?? '',
  );
  final commentFocusNode = FocusNode();
  final formKey = GlobalKey<FormState>();
  DateTime? paymentDate =
      initialPayment.fecha ?? (defaultDateToToday ? todayInEcuador() : null);
  DateTime? checkDate = initialPayment.fechaCheque;
  var fullPayment = initialFullPayment || lockFullPayment;
  var saving = false;
  // A new payment must not silently become cash. Historical NULL values are
  // preserved until the user explicitly selects a method.
  String? paymentMethod = initialPayment.metodoPago ?? 'efectivo';
  String? bankId = initialPayment.bancoEmisorCheque;
  final requireBankForCheque =
      initialPayment.valor == 0 || initialPayment.metodoPago != 'cheque';
  // New and comment-less payments keep this optional field collapsed. Existing
  // comments remain visible so editing never hides historical information.
  var showComment = initialPayment.comentario.trim().isNotEmpty;
  if (fullPayment && availableBalance > .005) {
    amountController.text = availableBalance.toStringAsFixed(2);
  }

  final result = await showDialog<PaymentEditorResult>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        backgroundColor: HgDialogTokens.panel(context),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: HgDialogTokens.border(context)),
        ),
        titlePadding: EdgeInsets.zero,
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
        actionsPadding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
        title: Container(
          padding: const EdgeInsets.fromLTRB(22, 18, 14, 16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xff591530), Color(0xff3d1a4a)],
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('ABONO DE FACTURA',
                        style: TextStyle(
                            color: Color(0xffc9a8d4),
                            fontSize: 11,
                            letterSpacing: 1.4,
                            fontWeight: FontWeight.w900)),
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
                  _responsivePaymentField(
                    label: 'Valor del abono',
                    field: TextFormField(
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
                        update(() {
                          if (fullPayment &&
                              (amount == null ||
                                  (amount - availableBalance).abs() > .005)) {
                            fullPayment = false;
                          }
                        });
                      },
                      decoration: hgDialogInputDecoration(context,
                          prefix: const Padding(
                            padding: EdgeInsets.only(left: 14, right: 4),
                            child: Text('\$',
                                style: TextStyle(
                                    fontSize: 26, fontWeight: FontWeight.w700)),
                          )),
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
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Text.rich(
                          TextSpan(children: [
                            const TextSpan(text: 'Saldo pendiente '),
                            TextSpan(
                                text:
                                    '\$${availableBalance.toStringAsFixed(2)}',
                                style: TextStyle(
                                    color: HgDialogTokens.accent(context),
                                    fontWeight: FontWeight.w700)),
                            const TextSpan(text: ' · quedará '),
                            TextSpan(
                                text:
                                    '\$${_remainingBalance(amountController.text, availableBalance).toStringAsFixed(2)}',
                                style: TextStyle(
                                    color: HgDialogTokens.accent(context),
                                    fontWeight: FontWeight.w700)),
                          ]),
                          style: TextStyle(
                              fontSize: 12.5,
                              color: HgDialogTokens.muted(context))),
                    ),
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
                  _responsivePaymentField(
                    label: 'Número de recibo',
                    field: TextFormField(
                      key: const ValueKey('payment-receipt'),
                      controller: receiptController,
                      keyboardType: TextInputType.number,
                      validator: (value) => validarNumeroRecibo(value ?? ''),
                      decoration: hgDialogInputDecoration(context,
                          hintText: 'Opcional'),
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
                            initialDate: paymentDate ?? todayInEcuador(),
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
                    child: Text('Método de pago',
                        style: Theme.of(context).textTheme.labelLarge),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final method in const [
                        'efectivo',
                        'transferencia',
                        'cheque',
                      ])
                        ChoiceChip(
                          key: ValueKey('payment-method-$method'),
                          label: Text(etiquetaMetodoPago(method)),
                          selected: paymentMethod == method,
                          onSelected: (_) async {
                            final checkNumber =
                                checkNumberController.text.trim();
                            if (method != 'cheque' &&
                                paymentMethod == 'cheque' &&
                                checkNumber.isNotEmpty) {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Cambiar método de pago'),
                                  content: const Text(
                                      'Se eliminará el número de cheque.'),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Cancelar'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Continuar'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed != true) return;
                            }
                            update(() {
                              paymentMethod = method;
                              if (method != 'cheque') {
                                checkNumberController.clear();
                                bankId = null;
                              }
                            });
                          },
                        ),
                    ],
                  ),
                  if (paymentMethod != null)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('Selecciona un método de pago.'),
                      ),
                    ),
                  if (paymentMethod == 'cheque') ...[
                    const SizedBox(height: 12),
                    _responsivePaymentField(
                      label: 'Número de cheque',
                      field: TextFormField(
                        key: const ValueKey('payment-check-number'),
                        controller: checkNumberController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          hintText: 'Ingrese el número',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (paymentMethod != 'cheque') return null;
                          if (value == null || value.trim().isEmpty) {
                            return 'Ingrese el número de cheque.';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    _responsivePaymentField(
                      label: 'Banco emisor',
                      field: DropdownButtonFormField<String>(
                        key: const ValueKey('payment-bank'),
                        initialValue: bankId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          hintText: 'Seleccione un banco',
                        ),
                        items: [
                          for (final bank in bancosEmisoresCheque)
                            DropdownMenuItem(
                              value: bank.id,
                              child: Row(
                                children: [
                                  Image.asset(bank.asset,
                                      width: 28, height: 28),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(bank.nombreCompleto)),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (value) => update(() => bankId = value),
                        validator: (value) => paymentMethod == 'cheque' &&
                                requireBankForCheque &&
                                (value == null || value.isEmpty)
                            ? 'Seleccione el banco emisor.'
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    StatefulBuilder(
                      builder: (context, updateCheckDate) => SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const ValueKey('payment-check-date'),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate:
                                  checkDate ?? paymentDate ?? todayInEcuador(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                              helpText: 'Fecha del cheque',
                            );
                            if (picked != null) {
                              updateCheckDate(() => checkDate = DateTime(
                                  picked.year, picked.month, picked.day));
                            }
                          },
                          icon: const Icon(Icons.event_available_outlined),
                          label: Text(checkDate == null
                              ? 'Fecha del cheque: No disponible'
                              : 'Fecha del cheque: ${_formatDate(checkDate!)}'),
                        ),
                      ),
                    ),
                  ],
                  if (paymentMethod == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Selecciona un método de pago.',
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (!showComment)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const ValueKey('add-payment-comment'),
                        onPressed: () {
                          update(() => showComment = true);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (context.mounted) {
                              commentFocusNode.requestFocus();
                            }
                          });
                        },
                        icon: const Icon(Icons.add_comment_outlined),
                        label: const Text('Añadir comentario'),
                      ),
                    )
                  else ...[
                    TextField(
                      key: const ValueKey('payment-comment'),
                      controller: commentController,
                      focusNode: commentFocusNode,
                      maxLines: 3,
                      onChanged: (_) => update(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Comentario',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const ValueKey('remove-payment-comment'),
                        onPressed: () async {
                          final hasText =
                              commentController.text.trim().isNotEmpty;
                          if (hasText) {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Quitar comentario'),
                                content: const Text(
                                    'Se eliminará el comentario registrado.'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Cancelar'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Quitar'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true) return;
                          }
                          update(() {
                            commentController.clear();
                            showComment = false;
                          });
                        },
                        child: const Text('Quitar comentario'),
                      ),
                    ),
                  ],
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
            key: const ValueKey('payment-save'),
            onPressed: saving
                ? null
                : () {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    if (!metodosPagoPermitidos.contains(paymentMethod)) {
                      update(() {});
                      return;
                    }
                    if (paymentMethod == 'cheque' &&
                        requireBankForCheque &&
                        (bankId == null || bankId!.isEmpty)) {
                      update(() {});
                      return;
                    }
                    update(() => saving = true);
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
                          numeroCheque: paymentMethod == 'cheque'
                              ? checkNumberController.text.trim()
                              : null,
                          bancoEmisorCheque:
                              paymentMethod == 'cheque' ? bankId : null,
                          fechaCheque:
                              paymentMethod == 'cheque' ? checkDate : null,
                        ),
                      ),
                    );
                  },
            child: Text(
              saving
                  ? 'Guardando...'
                  : initialFullPayment
                      ? 'Guardar'
                      : _saveLabel(amountController.text),
            ),
          ),
        ],
      ),
    ),
  );

  await Future<void>.delayed(kThemeAnimationDuration);
  amountController.dispose();
  receiptController.dispose();
  commentController.dispose();
  checkNumberController.dispose();
  commentFocusNode.dispose();
  return result;
}

String _saveLabel(String raw) {
  final amount = double.tryParse(raw.trim().replaceAll(',', '.'));
  return amount != null && amount > 0
      ? 'Guardar \$${amount.toStringAsFixed(2)}'
      : 'Guardar abono';
}

String _formatDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

double _remainingBalance(String raw, double available) {
  final amount = double.tryParse(raw.trim().replaceAll(',', '.')) ?? 0;
  return (available - amount).clamp(0, double.infinity).toDouble();
}
