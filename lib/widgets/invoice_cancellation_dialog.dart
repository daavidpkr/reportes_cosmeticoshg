import 'package:flutter/material.dart';

import '../models/factura.dart';
import 'hg_menu_widgets.dart';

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
  String? _noteError;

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
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 10, 16),
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF591530), Color(0xFF3D1A4A)],
            ),
          ),
          child: Row(children: [
            const Expanded(
              child: Text('Estado de la factura',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700)),
            ),
            IconButton(
              tooltip: 'Cerrar',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, color: Colors.white),
            ),
          ]),
        ),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Factura ${widget.reference}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      )),
            ),
            const SizedBox(height: 10),
            const Text(
              'Esta opción solo registra en la aplicación una anulación ya realizada ante el SRI o respaldada mediante nota de crédito. No anula el comprobante automáticamente en el SRI.',
            ),
            const SizedBox(height: 16),
            HgSelectField<String>(
              initialValue: _state,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Estado'),
              items: const [
                DropdownMenuItem(
                  value: 'pending_verification',
                  child:
                      HgDotLabel('Pendiente de verificar', Color(0xFFFFFF00)),
                ),
                DropdownMenuItem(
                  value: 'cancelled',
                  child: HgDotLabel('Anulada', Color(0xFFFF1744)),
                ),
              ],
              onChanged: (value) => setState(() {
                _state = value!;
                if (_state != 'cancelled') {
                  _note.clear();
                  _noteError = null;
                }
              }),
            ),
            if (_state == 'cancelled') ...[
              const SizedBox(height: 10),
              HgSelectField<String>(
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
                onChanged: (value) => setState(() {
                  _method = value!;
                  _noteError = null;
                  if (_method == 'sri') _note.clear();
                }),
              ),
              if (_method == 'credit_note')
                TextField(
                  controller: _note,
                  onChanged: (_) {
                    if (_noteError != null) setState(() => _noteError = null);
                  },
                  decoration: const InputDecoration(
                    labelText: 'Número de nota de crédito',
                  ).copyWith(errorText: _noteError),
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
            onPressed: () {
              if (_state == 'cancelled' &&
                  _method == 'credit_note' &&
                  _note.text.trim().isEmpty) {
                setState(
                    () => _noteError = 'Ingresa el número de nota de crédito.');
                return;
              }
              Navigator.pop(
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
                          ? _note.text.trim()
                          : null,
                  comment: _comment.text,
                ),
              );
            },
            child: const Text('Guardar estado'),
          ),
        ],
      );
}
