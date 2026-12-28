import 'package:flutter/material.dart';

import '../models/customer_history.dart';

class CustomerInvoiceMiniPanel extends StatelessWidget {
  const CustomerInvoiceMiniPanel({
    required this.invoices,
    required this.overdueOnly,
    super.key,
  });

  final List<CustomerHistoryInvoice> invoices;
  final bool overdueOnly;

  String _date(DateTime? value) => value == null
      ? 'Sin fecha'
      : '${value.day.toString().padLeft(2, '0')}/'
          '${value.month.toString().padLeft(2, '0')}/${value.year}';

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .72),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                    child: Text(
                        overdueOnly ? 'Facturas atrasadas' : 'Facturas totales',
                        style: Theme.of(context).textTheme.titleLarge)),
                IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close)),
              ]),
              Text('${invoices.length} registros'),
              if (overdueOnly)
                Text(
                    'Saldo atrasado: \$${invoices.fold<double>(0, (sum, item) => sum + item.balance).toStringAsFixed(2)}'),
              const SizedBox(height: 10),
              Expanded(
                child: invoices.isEmpty
                    ? const Center(child: Text('No hay facturas para mostrar.'))
                    : ListView.separated(
                        itemCount: invoices.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final invoice = invoices[index];
                          return ListTile(
                            tileColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            title: Text('Factura ${invoice.invoiceNumber}'),
                            subtitle: Text(
                                'Emision: ${_date(invoice.date)} · Vencimiento: ${_date(invoice.reminderDate)}\n'
                                'Estado: ${invoice.overdue ? 'Atrasada' : invoice.status}'),
                            trailing: Text(
                                '\$${invoice.balance.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                          );
                        }),
              ),
            ],
          ),
        ),
      );
}
