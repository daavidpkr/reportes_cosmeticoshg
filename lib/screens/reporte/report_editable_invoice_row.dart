import 'package:flutter/material.dart';

import '../../models/fila_venta.dart';
import '../../theme/hg_theme.dart';
import '../../widgets/hg_menu_widgets.dart';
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
            child: HgSelectField<String>(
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
          child: HgSelectField<String>(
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
        customRowBuilder:
            data.geometry.availableWidth >= 800 ? _customRow : null,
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
            DataCell(_commercialName()),
            DataCell(Text(data.date)),
            DataCell(_sellerField()),
            DataCell(_nailPolishField()),
            DataCell(Text(data.cancelled
                ? 'ANULADA'
                : '\$${data.sale.toStringAsFixed(2)}')),
            DataCell(_paymentsDataTable()),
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

  /// Defers construction of all editable cells until the row enters the
  /// viewport. The custom desktop layout already uses a lazy ListView, so
  /// eagerly creating the DataRow here defeated that virtualization.
  ReportInvoiceRow lazyRow(BuildContext context) => ReportInvoiceRow.lazy(
        status: data.status,
        dataBuilder: (context) => row(context).buildData(context),
        customRowBuilder:
            data.geometry.availableWidth >= 800 ? _customRow : null,
      );

  Color _rowBackground(BuildContext context) => switch (data.status) {
        ReportInvoiceRowStatus.paid => context.hg.positiveContainer,
        ReportInvoiceRowStatus.partialPayment => context.hg.warningContainer,
        ReportInvoiceRowStatus.overdue =>
          Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF173142)
              : const Color(0xFFE5F4FF),
        ReportInvoiceRowStatus.cancelled =>
          Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF4B2632)
              : const Color(0xFFFCE7EC),
        ReportInvoiceRowStatus.normal => context.hg.panel,
      };

  Color _rowBorder(BuildContext context) => switch (data.status) {
        ReportInvoiceRowStatus.paid => context.hg.positive,
        ReportInvoiceRowStatus.partialPayment => context.hg.warning,
        ReportInvoiceRowStatus.overdue =>
          Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF00B7FF)
              : const Color(0xFF168BC4),
        ReportInvoiceRowStatus.cancelled => context.hg.danger,
        ReportInvoiceRowStatus.normal =>
          Theme.of(context).colorScheme.outlineVariant,
      };

  Widget _compactPayment(BuildContext context, int index) {
    if (index >= data.payments.length) return const SizedBox.shrink();
    final payment = _payment(index);
    final text = '\$${payment.valor.toStringAsFixed(2)}';
    return Tooltip(
      message: _paymentTooltip(payment),
      child: InkWell(
        onTap: data.cancelled ? null : () => onPaymentPressed(index),
        borderRadius: BorderRadius.circular(99),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: context.hg.positiveContainer,
            border: Border.all(color: context.hg.positive),
            borderRadius: BorderRadius.circular(99),
          ),
          alignment: Alignment.center,
          child: Text(text,
              style: TextStyle(
                  color: context.hg.positive,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  Widget _commercialName() {
    final value = data.businessName.trim();
    final display =
        value.isEmpty || value.toLowerCase() == 'sin nombre comercial'
            ? '—'
            : value;
    return Tooltip(
      message: value.isEmpty ? 'Nombre comercial no registrado' : value,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          display,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style:
              value.isEmpty ? const TextStyle(color: Color(0xFF9D909D)) : null,
        ),
      ),
    );
  }

  Widget _paymentsDataTable() => Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 4,
          runSpacing: 3,
          children: [
            for (var i = 0; i < data.payments.length && i < 2; i++)
              if (_hasPayment(i)) _paymentButton(i),
            if (data.payments.length > 2)
              _additionalPayments()
            else if (data.balance > 0 && !data.cancelled)
              _additionalPayments(),
          ],
        ),
      );

  Widget _customRow(BuildContext context) {
    final values = <Widget>[
      Center(
          child: Text('${data.number}',
              style: TextStyle(
                  color: context.hg.plum, fontWeight: FontWeight.w700))),
      InkWell(
          onTap: onOpenDetail,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(visibleTableReference(data.reference),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                    data.invoiceNumber.isEmpty
                        ? 'Sin factura'
                        : data.invoiceNumber,
                    style:
                        const TextStyle(color: Color(0xFFCDC2CC), fontSize: 11))
              ])),
      _customerLink(data.customer, data.geometry.clientWidth, 'nombre'),
      _commercialName(),
      Text(data.date, maxLines: 1, softWrap: false),
      _compactSellerField(),
      _compactNailPolishField(),
      Align(
          alignment: Alignment.centerRight,
          child: Text(data.cancelled
              ? 'ANULADA'
              : '\$${data.sale.toStringAsFixed(2)}')),
      _compactPayments(context),
      Align(
          alignment: Alignment.centerRight,
          child: Text(data.cancelled
              ? 'ANULADA'
              : '\$${data.totalPayments.toStringAsFixed(2)}')),
      Align(
          alignment: Alignment.centerRight,
          child: Text(
              data.cancelled
                  ? 'ANULADA'
                  : '\$${data.balance.toStringAsFixed(2)}',
              style: const TextStyle(
                  fontSize: 14.5, fontWeight: FontWeight.w700))),
    ];
    return Container(
      key: ValueKey('desktop-row-${data.number}'),
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
          color: _rowBackground(context),
          border: Border.all(color: _rowBorder(context)),
          borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
              flex: ReportInvoiceTable.customColumnFlex[i],
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: values[i])),
      ]),
    );
  }

  bool _hasPayment(int index) {
    final payment = data.payments[index];
    return payment.value != 0 ||
        payment.receipt != null ||
        payment.comment.trim().isNotEmpty;
  }

  /// Muestra solo los abonos registrados y un único botón para añadir.
  Widget _compactPayments(BuildContext context) {
    final slots = data.payments.length.clamp(0, 2);
    final extra = data.payments.length - 2;
    int? free;
    for (var i = 0; i < slots; i++) {
      if (!_hasPayment(i)) {
        free = i;
        break;
      }
    }
    final canAdd = !data.cancelled && data.balance > 0;
    return Wrap(spacing: 5, runSpacing: 4, children: [
      for (var i = 0; i < slots; i++)
        if (_hasPayment(i)) _compactPayment(context, i),
      if (extra > 0)
        _additionalChip('+$extra', onAdditionalPayments)
      else if (canAdd)
        _additionalChip(
          '+ Abono',
          free == null ? onAdditionalPayments : () => onPaymentPressed(free!),
        ),
    ]);
  }

  Widget _compactSellerField() {
    final value = data.cancelled ? data.cancelledSellerOption : data.seller;
    return SizedBox(
      height: 30,
      child: HgSelectField<String>(
        initialValue: value.isEmpty ? null : value,
        isExpanded: true,
        icon: const Icon(Icons.keyboard_arrow_down, size: 16),
        decoration: InputDecoration(
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          filled: true,
          fillColor: Colors.black.withValues(alpha: .18),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: Colors.white12)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: Colors.white12)),
        ),
        items: [
          DropdownMenuItem(
              value: data.cancelledSellerOption,
              child: Text(data.cancelledSellerOption)),
          ...data.sellers.map((seller) => DropdownMenuItem(
              value: seller.value,
              child:
                  Text(seller.selectedLabel, overflow: TextOverflow.ellipsis))),
        ],
        onChanged:
            data.cancelled ? null : (value) => onSellerChanged(value ?? ''),
      ),
    );
  }

  Widget _compactNailPolishField() => SizedBox(
        width: 48,
        height: 30,
        child: TextFormField(
          initialValue: data.nailPolish == 0 ? '' : '${data.nailPolish}',
          enabled: !data.cancelled,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            filled: true,
            fillColor: Colors.black.withValues(alpha: .18),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: Colors.white12)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(color: Colors.white12)),
          ),
          onChanged: onNailPolishChanged,
        ),
      );

  Widget _additionalChip(String label, VoidCallback onTap) => Tooltip(
        message: label == '+ Abono' ? 'Añadir abono' : 'Ver más abonos',
        child: InkWell(
          onTap: data.cancelled ? null : onTap,
          borderRadius: BorderRadius.circular(99),
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .18),
                border: Border.all(color: Colors.white24),
                borderRadius: BorderRadius.circular(99)),
            child: Center(
              widthFactor: 1,
              child: Text(label,
                  style: const TextStyle(
                      color: Color(0xFFC9A8D4),
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      );
}
