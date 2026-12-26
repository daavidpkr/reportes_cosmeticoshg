import 'package:flutter/material.dart';

import 'report_responsive_layout.dart';

class ReportDesktopFilters extends StatelessWidget {
  const ReportDesktopFilters({
    required this.layout,
    required this.search,
    required this.seller,
    required this.status,
    required this.paymentTerm,
    required this.clear,
    required this.deleteCustomer,
    super.key,
  });

  final ReportResponsiveLayout layout;
  final Widget search;
  final Widget seller;
  final Widget status;
  final Widget paymentTerm;
  final Widget clear;
  final Widget deleteCustomer;

  @override
  Widget build(BuildContext context) {
    final gap = layout.compact ? 8.0 : 10.0;
    return Column(
      key: const ValueKey('report-toolbar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: search),
          SizedBox(width: gap),
          seller,
          SizedBox(width: gap),
          paymentTerm,
        ]),
        SizedBox(height: gap),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                spacing: gap,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [status, clear],
              ),
            ),
            SizedBox(width: gap),
            deleteCustomer,
          ],
        ),
      ],
    );
  }
}
