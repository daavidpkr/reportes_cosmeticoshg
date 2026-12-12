import 'package:flutter/material.dart';

import 'report_responsive_layout.dart';

class ReportDesktopContent extends StatelessWidget {
  const ReportDesktopContent({
    required this.header,
    required this.summary,
    required this.filters,
    required this.table,
    super.key,
  });

  final Widget Function(ReportResponsiveLayout layout) header;
  final Widget Function(ReportResponsiveLayout layout) summary;
  final Widget Function(ReportResponsiveLayout layout) filters;
  final Widget table;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final layout = ReportResponsiveLayout.forWidth(constraints.maxWidth);
          return ReportDesktopFrame(
            layout: layout,
            header: header(layout),
            kpis: summary(layout),
            toolbar: filters(layout),
            table: table,
          );
        },
      );
}
