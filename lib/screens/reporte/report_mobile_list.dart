import 'package:flutter/material.dart';

import '../../models/fila_venta.dart';

class ReportMobileInvoiceList extends StatelessWidget {
  const ReportMobileInvoiceList({
    required this.invoices,
    required this.itemBuilder,
    super.key,
  });

  final List<FilaVenta> invoices;
  final Widget Function(BuildContext context, FilaVenta invoice) itemBuilder;

  @override
  Widget build(BuildContext context) {
    if (invoices.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('No hay registros para mostrar.')),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      sliver: SliverList.separated(
        itemCount: invoices.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) => itemBuilder(context, invoices[index]),
      ),
    );
  }
}

class ReportMobileDeleteFooter extends StatelessWidget {
  const ReportMobileDeleteFooter({
    required this.onDelete,
    required this.backgroundColor,
    super.key,
  });

  final VoidCallback onDelete;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 110),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onDelete,
              style: FilledButton.styleFrom(
                backgroundColor: backgroundColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Eliminar reporte'),
            ),
          ),
        ),
      );
}
