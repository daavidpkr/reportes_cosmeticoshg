import 'package:flutter/material.dart';

class ReportMobileFilterControls extends StatelessWidget {
  const ReportMobileFilterControls({
    required this.search,
    required this.seller,
    required this.status,
    required this.paymentTerm,
    required this.monthlyReportAction,
    required this.clearAction,
    required this.deleteCustomerAction,
    super.key,
  });

  final Widget search;
  final Widget seller;
  final Widget status;
  final Widget paymentTerm;
  final Widget monthlyReportAction;
  final Widget clearAction;
  final Widget deleteCustomerAction;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          search,
          const SizedBox(height: 12),
          status,
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: seller),
            const SizedBox(width: 8),
            Expanded(child: paymentTerm),
          ]),
        ],
      );
}
