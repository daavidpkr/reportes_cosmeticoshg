import 'package:flutter/material.dart';

import '../models/factura.dart';

Future<InvoiceCancellation?> showInvoiceCancellationDialog(
  BuildContext context, {
  required String reference,
  InvoiceOperationalStatus initialStatus = InvoiceOperationalStatus.cancelled,
}) =>
    showDialog<InvoiceCancellation>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _InvoiceCancellationDialog(
        reference: reference,
        initialStatus: initialStatus,
      ),
    );

class _InvoiceCancellationDialog extends StatefulWidget {
  const _InvoiceCancellationDialog({
    required this.reference,
    required this.initialStatus,
  });

  final String reference;
  final InvoiceOperationalStatus initialStatus;

  @override
  State<_InvoiceCancellationDialog> createState() =>
      _InvoiceCancellationDialogState();
}

class _InvoiceCancellationDialogState
    extends State<_InvoiceCancellationDialog> {
  late String _state;
  String _method = 'sri';
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  final _note = TextEditingController();
  final _comment = TextEditingController();

  @override
  void initState() {
    super.initState();
    _state = widget.initialStatus == InvoiceOperationalStatus.cancelled
        ? 'cancelled'
        : 'pending_verification';
  }

  @override
  void dispose() {
    _note.dispose();
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Estado de factura ${widget.reference}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
              'Esta opción solo registra en la aplicación una anulación ya realizada ante el SRI o respaldada mediante nota de crédito. No anula el comprobante automáticamente en el SRI.',
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _state,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: const [
                DropdownMenuItem(
                  value: 'pending_verification',
                  child: Text('Pendiente de verificar'),
                ),
                DropdownMenuItem(value: 'cancelled', child: Text('Anulada')),
              ],
              onChanged: (value) => setState(() => _state = value!),
            ),
            if (_state == 'cancelled') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _method,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Método'),
                items: const [
                  DropdownMenuItem(value: 'sri', child: Text('Anulada en SRI')),
                  DropdownMenuItem(
                    value: 'credit_note',
                    child: Text('Nota de crédito'),
                  ),
                ],
                onChanged: (value) => setState(() => _method = value!),
              ),
              if (_method == 'credit_note')
                TextField(
                  controller: _note,
                  decoration: const InputDecoration(
                    labelText: 'Número de nota de crédito',
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Fecha de confirmación: ${_date.toIso8601String().substring(0, 10)}',
                ),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    initialDate: _date,
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
            ],
            TextField(
              controller: _comment,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Motivo opcional'),
            ),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              InvoiceCancellation(
                status: _state == 'cancelled'
                    ? InvoiceOperationalStatus.cancelled
                    : InvoiceOperationalStatus.pendingVerification,
                method: _state == 'cancelled'
                    ? (_method == 'sri'
                        ? InvoiceCancellationMethod.sri
                        : InvoiceCancellationMethod.creditNote)
                    : null,
                confirmedAt: _state == 'cancelled' ? _date : null,
                creditNoteNumber:
                    _state == 'cancelled' && _method == 'credit_note'
                        ? _note.text
                        : null,
                comment: _comment.text,
              ),
            ),
            child: const Text('Guardar estado'),
          ),
        ],
      );
}
