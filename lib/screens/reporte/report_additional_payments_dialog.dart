import 'package:flutter/material.dart';

import '../../models/fila_venta.dart';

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
  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    return AlertDialog(
      title: const Text('Abonos adicionales'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (row.abonos.length == 2)
              const Text('No hay abonos adicionales en esta fila.'),
            for (var index = 2; index < row.abonos.length; index++)
              ListTile(
                title: Text('Abono ${index + 1}'),
                subtitle: Text(
                  'Número de recibo: '
                  '${row.abonos[index].numeroRecibo?.toString() ?? 'Sin número de recibo (registro histórico)'}\n'
                  'Comentario: ${row.abonos[index].comentario.isEmpty ? 'Sin comentario' : row.abonos[index].comentario}',
                ),
                trailing: Text(
                  '\$${row.abonos[index].valor.toStringAsFixed(2)}',
                ),
                onTap: row.anulada
                    ? null
                    : () async {
                        await widget.onEdit(index);
                        if (mounted) setState(() {});
                      },
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        FilledButton.icon(
          onPressed: row.anulada
              ? null
              : () async {
                  await widget.onAdd();
                  if (mounted) setState(() {});
                },
          icon: const Icon(Icons.add),
          label: const Text('Añadir abono'),
        ),
      ],
    );
  }
}
