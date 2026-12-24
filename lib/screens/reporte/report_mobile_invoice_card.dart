import 'package:flutter/material.dart';

import '../../theme/hg_theme.dart';
import 'report_invoice_table.dart';

@immutable
class ReportMobileInvoiceCardData {
  const ReportMobileInvoiceCardData({
    required this.number,
    required this.customerName,
    required this.reference,
    required this.invoiceNumber,
    required this.balance,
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
    final brightness = Theme.of(context).brightness;
    final statusColor = data.cancelled
        ? context.hg.danger
        : data.paid
            ? context.hg.positive
            : data.partialPayment
                ? context.hg.warning
                : null;
    final statusBorderColor = data.cancelled
        ? const Color(0xFFFF1744)
        : data.paid
            ? const Color(0xFF00E676)
            : data.partialPayment
                ? brightness == Brightness.dark
                    ? const Color(0xFFFFFF00)
                    : const Color(0xFFFFC400)
                : Theme.of(context).colorScheme.outlineVariant;
    final sellerValues = data.sellers.map((seller) => seller.value).toSet();
    final selectedSeller =
        sellerValues.contains(data.seller) ? data.seller : null;
    final status = data.cancelled
        ? 'Anulada'
        : data.paid
            ? 'Pagada'
            : data.partialPayment
                ? 'Abono'
                : (data.statusLabel ?? 'Pendiente');
    return Container(
      decoration: BoxDecoration(
        color: statusColor?.withValues(
              alpha: brightness == Brightness.dark ? .28 : .24,
            ) ??
            context.hg.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: statusBorderColor,
          width: statusColor == null ? 1 : 1.4,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onOpenDetail,
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color:
                              Theme.of(context).colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${data.number}',
                          style: TextStyle(
                            color: context.hg.plum,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(
                                color: statusColor ?? context.hg.mutedText,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(status,
                                  style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700)),
                            ),
                            if (data.sellerDisplay?.isNotEmpty == true)
                              Tooltip(
                                message:
                                    data.sellerTooltip ?? data.sellerDisplay!,
                                child: Text(data.sellerDisplay!,
                                    style: TextStyle(
                                        color: context.hg.mutedText,
                                        fontSize: 11.5)),
                              ),
                            if (data.nailPolish.isNotEmpty)
                              Text('Esmaltes: ${data.nailPolish}',
                                  style: TextStyle(
                                      color: context.hg.mutedText,
                                      fontSize: 11.5)),
                          ],
                        ),
                        if (data.onSellerChanged != null) ...[
                          const SizedBox(height: 6),
                          if (data.onSellerChanged != null)
                            DropdownButton<String>(
                              value: selectedSeller,
                              isDense: true,
                              isExpanded: true,
                              underline: const SizedBox.shrink(),
                              selectedItemBuilder: (_) => [
                                DropdownMenuItem<String>(
                                  value: data.cancelled ? '' : 'ANULADA',
                                  child: const Text('Vendedor: ANULADA'),
                                ),
                                ...data.sellers.map(
                                  (seller) => DropdownMenuItem<String>(
                                    value: seller.value,
                                    child: Tooltip(
                                      message: 'Vendedor: ${seller.label}',
                                      child: Text(
                                        'Vendedor: ${seller.selectedLabel}',
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              items: [
                                DropdownMenuItem<String>(
                                  value: data.cancelled ? '' : 'ANULADA',
                                  child: const Text('Vendedor: ANULADA'),
                                ),
                                ...data.sellers
                                    .map((seller) => DropdownMenuItem<String>(
                                          value: seller.value,
                                          child:
                                              Text('Vendedor: ${seller.label}'),
                                        )),
                              ],
                              onChanged: (value) =>
                                  data.onSellerChanged!(value ?? ''),
                            )
                          else
                            Tooltip(
                              message: data.sellerTooltip ??
                                  data.sellerDisplay ??
                                  data.seller,
                              child: Text(
                                'Vendedor: ${data.sellerDisplay ?? data.seller}',
                                style: TextStyle(
                                    color: context.hg.mutedText, fontSize: 11),
                              ),
                            ),
                        ],
                        const SizedBox(height: 1),
                        Semantics(
                          button: true,
                          label: 'Abrir detalle de factura',
                          child: InkWell(
                            key: ValueKey(
                              'mobile-invoice-reference-${data.number}',
                            ),
                            borderRadius: BorderRadius.circular(6),
                            onTap: onOpenDetail,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 40),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  [
                                    if (data.reference.isNotEmpty)
                                      'Ref. ${visibleTableReference(data.reference)}',
                                    if (data.invoiceNumber.isNotEmpty)
                                      data.invoiceNumber,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.hg.mutedText,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            data.cancelled
                                ? 'ANULADA'
                                : '\$${data.balance.toStringAsFixed(2)}',
                            style: TextStyle(
                              color: context.hg.burgundy,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'saldo',
                            style: TextStyle(
                              color: context.hg.mutedText,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right,
                        size: 22,
                        color: context.hg.mutedText,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
