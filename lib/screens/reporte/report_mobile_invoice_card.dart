import 'package:flutter/material.dart';

import 'report_invoice_table.dart';
import '../../theme/hg_theme.dart';
import '../../widgets/hg_menu_widgets.dart';

const _mobileText = Color(0xFFF5EFF4);
const _mobileMuted = Color(0xFFCDC2CC);

@immutable
class ReportMobileInvoiceCardData {
  const ReportMobileInvoiceCardData({
    required this.number,
    required this.customerName,
    required this.reference,
    required this.invoiceNumber,
    required this.balance,
    this.sale = 0,
    required this.cancelled,
    required this.paid,
    required this.partialPayment,
    this.seller = '',
    this.sellerDisplay,
    this.sellerTooltip,
    this.nailPolish = '',
    this.statusLabel,
    this.sellers = const [],
    this.onSellerChanged,
  });

  final int number;
  final String customerName;
  final String reference;
  final String invoiceNumber;
  final double balance;
  final double sale;
  final bool cancelled;
  final bool paid;
  final bool partialPayment;
  final String seller;
  final String? sellerDisplay;
  final String? sellerTooltip;
  final String nailPolish;
  final String? statusLabel;
  final List<({String value, String label, String selectedLabel})> sellers;
  final ValueChanged<String>? onSellerChanged;
}

class ReportMobileInvoiceCard extends StatelessWidget {
  const ReportMobileInvoiceCard({
    required this.data,
    this.onOpenDetail,
    super.key,
  });

  final ReportMobileInvoiceCardData data;
  final VoidCallback? onOpenDetail;

  @override
  Widget build(BuildContext context) {
    final status = data.cancelled
        ? 'Anulada'
        : data.paid
            ? 'Pagada'
            : data.partialPayment
                ? 'Abono'
                : (data.statusLabel ?? 'Pendiente');
    final overdue = status == 'Atrasada' || status == 'Vencida';
    final colors = context.hg;
    final color = data.cancelled
        ? colors.danger
        : data.paid
            ? colors.positive
            : data.partialPayment
                ? colors.warning
                : overdue
                    ? (Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF00B7FF)
                        : const Color(0xFF168BC4))
                    : Theme.of(context).colorScheme.outlineVariant;
    final background = data.cancelled
        ? (Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF4B2632)
            : const Color(0xFFFCE7EC))
        : data.paid
            ? colors.positiveContainer
            : data.partialPayment
                ? colors.warningContainer
                : overdue
                    ? (Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF173142)
                        : const Color(0xFFE5F4FF))
                    : colors.panel;
    final selectedSeller = data.cancelled ? '' : data.seller;
    return Container(
      decoration: BoxDecoration(
        color: background,
        border: Border.all(
            color: color,
            width: data.cancelled || data.paid || data.partialPayment || overdue
                ? 1.4
                : 1),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenDetail,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8)),
                child: Text('${data.number}',
                    style: TextStyle(
                        color: colors.plum,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.customerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: _mobileText,
                          fontSize: 13.5,
                          height: 1.3,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(99)),
                          child: Text(status,
                              style: TextStyle(
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? const Color(0xFF171217)
                                      : Theme.of(context).colorScheme.onSurface,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700)),
                        ),
                        if (data.cancelled)
                          const Text('Vendedor: ANULADA',
                              style: TextStyle(
                                  color: _mobileMuted, fontSize: 11.5))
                        else if (data.onSellerChanged != null)
                          _sellerDropdown(context, selectedSeller)
                        else if (data.sellerDisplay?.isNotEmpty == true)
                          Text(data.sellerDisplay!,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: _mobileMuted, fontSize: 11.5)),
                        Text(
                          'Ref. ${visibleTableReference(data.reference)} · Esmaltes: ${data.nailPolish}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: _mobileMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(data.cancelled ? 'ANULADA' : _money(data.balance),
                      style: const TextStyle(
                          color: _mobileText,
                          fontSize: 20,
                          height: 1.1,
                          fontWeight: FontWeight.w700)),
                  const Text('saldo',
                      style: TextStyle(color: _mobileMuted, fontSize: 11)),
                  Text('de ${data.cancelled ? '—' : _money(data.sale)}',
                      style:
                          const TextStyle(color: _mobileMuted, fontSize: 11)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sellerDropdown(BuildContext context, String selected) {
    final values = data.sellers.map((seller) => seller.value).toSet();
    final value = values.contains(selected) ? selected : null;
    return Container(
      constraints: const BoxConstraints(maxWidth: 105),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(99)),
      child: HgSelectButton<String>(
        value: value,
        minWidth: 96,
        isDense: true,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        icon: const Icon(Icons.keyboard_arrow_down,
            size: 14, color: _mobileMuted),
        dropdownColor: context.hg.panel,
        style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface, fontSize: 11.5),
        hint: Text(data.sellerDisplay ?? 'Vendedor',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _mobileMuted, fontSize: 11.5)),
        selectedItemBuilder: (_) => [
          const Align(
              alignment: Alignment.centerLeft,
              child: Text('Vendedor: ANULADA',
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
          ...data.sellers.map((seller) => Align(
              alignment: Alignment.centerLeft,
              child: Text(seller.selectedLabel,
                  maxLines: 1, overflow: TextOverflow.ellipsis))),
        ],
        items: [
          const DropdownMenuItem<String>(
              value: 'ANULADA', child: Text('Vendedor: ANULADA')),
          ...data.sellers.map((seller) => DropdownMenuItem<String>(
                value: seller.value,
                child:
                    Text(seller.selectedLabel, overflow: TextOverflow.ellipsis),
              )),
        ],
        onChanged: (value) => data.onSellerChanged?.call(value ?? ''),
      ),
    );
  }

  String _money(double value) =>
      '\$${value.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]},')}';
}
