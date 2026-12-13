import 'package:flutter/material.dart';

@immutable
class ReportMobileInvoiceCustomerData {
  const ReportMobileInvoiceCustomerData({required this.name});

  final String name;
}

class ReportMobileInvoiceCustomer extends StatelessWidget {
  const ReportMobileInvoiceCustomer({
    required this.data,
    super.key,
  });

  final ReportMobileInvoiceCustomerData data;

  @override
  Widget build(BuildContext context) => Text(
        data.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      );
}
