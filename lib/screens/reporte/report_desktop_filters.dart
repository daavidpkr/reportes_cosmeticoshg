import 'package:flutter/material.dart';

import '../../theme/hg_theme.dart';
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
    required this.download,
    required this.monthlyReport,
    super.key,
  });

  final ReportResponsiveLayout layout;
  final Widget search;
  final Widget seller;
  final Widget status;
  final Widget paymentTerm;
  final Widget clear;
  final Widget deleteCustomer;
  final Widget download;
  final Widget monthlyReport;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('report-toolbar'),
        padding: EdgeInsets.all(layout.compact ? 8 : 12),
        decoration: BoxDecoration(
          color: context.hg.panel,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final actions = [
              seller,
              status,
              paymentTerm,
              clear,
              deleteCustomer,
              download,
              monthlyReport
            ];
            final gap = layout.compact ? 6.0 : 10.0;
            if (constraints.maxWidth >= 1450) {
              return Row(children: [
                Expanded(child: search),
                SizedBox(width: gap),
                for (var i = 0; i < actions.length; i++) ...[
                  actions[i],
                  if (i < actions.length - 1) SizedBox(width: gap),
                ],
              ]);
            }
            return Wrap(
              spacing: gap,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width:
                      constraints.maxWidth >= 1180 ? 280 : constraints.maxWidth,
                  child: search,
                ),
                ...actions,
              ],
            );
          },
        ),
      );
}
