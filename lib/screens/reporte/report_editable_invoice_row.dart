import 'package:flutter/material.dart';

import '../../models/fila_venta.dart';
import '../../theme/hg_theme.dart';
import 'report_invoice_table.dart';
import 'report_responsive_layout.dart';

@immutable
class ReportEditableInvoiceRowData {
  ReportEditableInvoiceRowData({
    required this.number,
    required this.reference,
    required this.customer,
    required this.businessName,
    required this.customerId,
    required this.date,
    required this.invoiceNumber,
    required this.seller,
    required this.cancelledSellerOption,
    required this.nailPolish,
    required this.sale,
    required this.cancelled,
    required this.totalPayments,
    required this.balance,
    required this.status,
    required List<({double value, int? receipt, String comment})> payments,
    required List<({String value, String label, String selectedLabel})> sellers,
    required this.geometry,
    required this.scale,
  })  : payments = List.unmodifiable(payments),
        sellers = List.unmodifiable(sellers);

  final int number;
  final String reference;
  final String customer;
  final String businessName;
  final String? customerId;
  final String date;
  final String invoiceNumber;
  final String seller;
  final String cancelledSellerOption;
  final int nailPolish;
  final double sale;
  final bool cancelled;
  final double totalPayments;
  final double balance;
  final ReportInvoiceRowStatus status;
  final List<({double value, int? receipt, String comment})> payments;
  final List<({String value, String label, String selectedLabel})> sellers;
  final ReportTableGeometry geometry;
  final double scale;
}

class ReportEditableInvoiceRow {
  const ReportEditableInvoiceRow({
    required this.data,
    required this.onSellerChanged,
    required this.onNailPolishChanged,
    required this.onPaymentPressed,
    required this.onAdditionalPayments,
    this.onOpenDetail,
    this.onOpenCustomerProfile,
  });

  final ReportEditableInvoiceRowData data;
  final ValueChanged<String> onSellerChanged;
  final ValueChanged<String> onNailPolishChanged;
  final ValueChanged<int> onPaymentPressed;
  final VoidCallback onAdditionalPayments;
  final VoidCallback? onOpenDetail;
  final VoidCallback? onOpenCustomerProfile;

  Abono _payment(int index) {
    final payment = data.payments[index];
    return Abono(
      valor: payment.value,
      numeroRecibo: payment.receipt,
      comentario: payment.comment,
    );
  }

  String _paymentTooltip(Abono payment) => payment.valor == 0
      ? 'A\u00f1adir abono'
      : 'N\u00famero de recibo: '
          '${payment.numeroRecibo?.toString() ?? 'Sin n\u00famero de recibo (registro hist\u00f3rico)'}\n'
          'Comentario: ${payment.comentario.isEmpty ? 'Sin comentario' : payment.comentario}';

  Widget _paymentButton(int index) {
    final payment = _payment(index);
    return ReportPaymentButton(
      payment: payment,
      tooltip: data.cancelled ? 'Factura anulada' : _paymentTooltip(payment),
      fontSize: 14 * data.scale,
      buttonKey: ValueKey('report-payment-$index'),
      onPressed: data.cancelled ? null : () => onPaymentPressed(index),
    );
  }

  Widget _additionalPayments() {
    final extra = data.payments.length - 2;
    return SizedBox(
      width: 42 * data.scale,
      height: ReportPaymentButton.touchHeight,
      child: IconButton.filledTonal(
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        tooltip: data.cancelled
            ? 'Factura anulada'
            : extra > 0
                ? 'Ver o a\u00f1adir abonos ($extra)'
                : 'A\u00f1adir otro abono a esta fila',
        onPressed: data.cancelled ? null : onAdditionalPayments,
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(Icons.add, size: 20 * data.scale),
            if (extra > 0)
              Positioned(
                right: -9,
                top: -9,
                child: CircleAvatar(
                  radius: 8,
                  child: Text('$extra', style: const TextStyle(fontSize: 9)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _nailPolishField() => data.cancelled
      ? SizedBox(
          width: 58,
          child: Semantics(
            label: 'Esmalte: —. Factura anulada',
            child: const Align(
              alignment: Alignment.center,
              child: Text('—'),
            ),
          ),
        )
      : SizedBox(
          width: 58 * data.scale,
          child: TextFormField(
            initialValue: data.nailPolish == 0 ? '' : '${data.nailPolish}',
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 7, vertical: 10),
              border: OutlineInputBorder(),
            ),
            onChanged: onNailPolishChanged,
          ),
        );

  Widget _sellerField() => data.cancelled
      ? SizedBox(
          width: data.geometry.sellerWidth,
          child: Semantics(
            label: 'Vendedor de factura anulada; ANULADA no es un vendedor',
            child: DropdownButtonFormField<String>(
              initialValue: data.seller,
              isExpanded: true,
              icon: const SizedBox.shrink(),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('ANULADA'),
                ),
                ...data.sellers.map((seller) => DropdownMenuItem<String>(
                      value: seller.value,
                      child:
                          Text(seller.label, overflow: TextOverflow.ellipsis),
                    )),
              ],
              selectedItemBuilder: (_) => [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('ANULADA'),
                ),
                ...data.sellers.map((seller) => Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Tooltip(
                          message: seller.label,
                          child: Text(seller.selectedLabel, maxLines: 1),
                        ),
                      ),
                    )),
              ],
              onChanged: (value) => onSellerChanged(value ?? ''),
            ),
          ),
        )
      : _legacySellerField();

  Widget _legacySellerField() => data.cancelled
      ? SizedBox(
          width: data.geometry.sellerWidth,
          child: Semantics(
            label: data.seller.trim().isEmpty
                ? 'Vendedor: No aplica. Las facturas anuladas no requieren vendedor'
                : 'Vendedor: ${data.seller}. Factura anulada; solo lectura',
            child: Tooltip(
              message: data.seller.trim().isEmpty
                  ? 'Las facturas anuladas no requieren vendedor'
                  : 'Vendedor histórico; las facturas anuladas no permiten editarlo',
              child: InputDecorator(
                isEmpty: data.seller.trim().isEmpty,
                decoration: const InputDecoration(
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  border: OutlineInputBorder(),
                ),
                child: Text(
                  data.seller.trim().isEmpty ? 'No aplica' : data.seller,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        )
      : SizedBox(
          width: data.geometry.sellerWidth,
          child: DropdownButtonFormField<String>(
            initialValue: data.seller.isEmpty ? null : data.seller,
            isExpanded: true,
            icon: const SizedBox.shrink(),
            hint: const Text('Escoger'),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              border: OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem<String>(
                value: data.cancelledSellerOption,
                child: Text(data.cancelledSellerOption),
              ),
              ...data.sellers.map((seller) => DropdownMenuItem<String>(
                    value: seller.value,
                    child: Text(seller.label, overflow: TextOverflow.ellipsis),
                  )),
            ],
            selectedItemBuilder: (_) => [
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('ANULADA'),
              ),
              ...data.sellers.map((seller) => Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Tooltip(
                        message: seller.label,
                        child: Text(seller.selectedLabel, maxLines: 1),
                      ),
                    ),
                  )),
            ],
            onChanged: (value) => onSellerChanged(value ?? ''),
          ),
        );

  Widget _customerLink(String text, double width, String field) {
    final enabled = data.customerId?.trim().isNotEmpty == true;
    return Semantics(
      button: enabled,
      label: enabled ? 'Abrir perfil por $field: $text' : text,
      child: Tooltip(
        message: enabled ? 'Abrir perfil del cliente' : text,
        child: InkWell(
          onTap: enabled ? onOpenCustomerProfile : null,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 48, maxWidth: width),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
      ),
    );
  }

  ReportInvoiceRow row(BuildContext context) => ReportInvoiceRow(
        status: data.status,
        data: DataRow(
          key: ValueKey(data.number),
          cells: [
            DataCell(
              Container(
                width: 24 * data.scale,
                height: 24 * data.scale,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${data.number}',
                  style: TextStyle(
                    color: context.hg.plum,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            DataCell(
              SizedBox(
                width: 72 * data.scale,
                child: Center(
                  child: Text(
                    visibleTableReference(data.reference),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              onTap: onOpenDetail,
            ),
            DataCell(_customerLink(
              data.customer,
              data.geometry.clientWidth,
              'nombre',
            )),
            DataCell(_customerLink(
              data.businessName,
              data.geometry.businessNameWidth,
              'nombre comercial',
            )),
            DataCell(Text(data.date)),
            DataCell(Text(data.invoiceNumber)),
            DataCell(_sellerField()),
            DataCell(_nailPolishField()),
            DataCell(Text(data.cancelled
                ? 'ANULADA'
                : '\$${data.sale.toStringAsFixed(2)}')),
            DataCell(_paymentButton(0)),
            DataCell(_paymentButton(1)),
            DataCell(_additionalPayments()),
            DataCell(Text(data.cancelled
                ? 'ANULADA'
                : '\$${data.totalPayments.toStringAsFixed(2)}')),
            DataCell(
              Text(
                data.cancelled
                    ? 'ANULADA'
                    : '\$${data.balance.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
}
