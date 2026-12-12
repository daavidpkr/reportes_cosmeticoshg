import 'package:flutter/material.dart';

import '../../theme/hg_theme.dart';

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
          Container(
            decoration: BoxDecoration(
              color: context.hg.panel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x0A3D1A4A),
                    blurRadius: 12,
                    offset: Offset(0, 4)),
              ],
            ),
            child: search,
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: seller),
            const SizedBox(width: 8),
            Expanded(child: status)
          ]),
          const SizedBox(height: 8),
          paymentTerm,
          const SizedBox(height: 12),
          monthlyReportAction,
          const SizedBox(height: 8),
          clearAction,
          const SizedBox(height: 8),
          deleteCustomerAction,
        ],
      );
}
