import 'package:flutter/material.dart';

import '../../services/supabase_reportes_service.dart';
import '../../theme/hg_theme.dart';
import 'report_responsive_layout.dart';

class ReportSummaryCards extends StatelessWidget {
  const ReportSummaryCards({
    required this.layout,
    required this.historicalAggregates,
    required this.monthlyValues,
    required this.historicalColors,
    required this.monthlyColors,
    required this.labels,
    super.key,
  });

  final ReportResponsiveLayout layout;
  final ReportAggregates historicalAggregates;
  final List<String> monthlyValues;
  final ({Color foreground, Color background}) historicalColors;
  final ({Color foreground, Color background}) monthlyColors;
  final List<String> labels;

  @override
  Widget build(BuildContext context) => Column(
        key: const ValueKey('report-kpis'),
        children: [
          Row(
            children: [
              _ReportDesktopKpi(
                title: labels[0],
                value:
                    '\$${historicalAggregates.historicalSales.toStringAsFixed(2)}',
                icon: Icons.payments_outlined,
                color: historicalColors.foreground,
                background: historicalColors.background,
                layout: layout,
              ),
              _ReportDesktopKpi(
                title: labels[1],
                value:
                    '\$${historicalAggregates.totalReceivable.toStringAsFixed(2)}',
                icon: Icons.account_balance_wallet_outlined,
                color: historicalColors.foreground,
                background: historicalColors.background,
                layout: layout,
              ),
              _ReportDesktopKpi(
                title: labels[2],
                value: '${historicalAggregates.historicalNailPolish}',
                icon: Icons.brush_outlined,
                color: historicalColors.foreground,
                background: historicalColors.background,
                layout: layout,
                last: true,
              ),
            ],
          ),
          SizedBox(height: layout.compact ? 7 : 14),
          Row(
            children: [
              _ReportDesktopKpi(
                title: labels[3],
                value: monthlyValues[0],
                icon: Icons.payments_outlined,
                color: monthlyColors.foreground,
                background: monthlyColors.background,
                layout: layout,
              ),
              _ReportDesktopKpi(
                title: labels[4],
                value: monthlyValues[1],
                icon: Icons.check_circle_outline,
                color: monthlyColors.foreground,
                background: monthlyColors.background,
                layout: layout,
              ),
              _ReportDesktopKpi(
                title: labels[5],
                value: monthlyValues[2],
                icon: Icons.schedule,
                color: monthlyColors.foreground,
                background: monthlyColors.background,
                layout: layout,
                last: true,
              ),
            ],
          ),
        ],
      );
}

class _ReportDesktopKpi extends StatelessWidget {
  const _ReportDesktopKpi({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
    required this.layout,
    this.last = false,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;
  final ReportResponsiveLayout layout;
  final bool last;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          height: layout.compact ? 88 : 102,
          margin: EdgeInsets.only(right: last ? 0 : (layout.compact ? 7 : 14)),
          padding: EdgeInsets.all(layout.compact ? 10 : 16),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: background == context.hg.panel
                  ? Theme.of(context).colorScheme.outlineVariant
                  : Colors.transparent,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: layout.compact ? 12 : 13,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: context.hg.mutedText,
                ),
              ),
              SizedBox(height: layout.compact ? 7 : 10),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      value,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: layout.compact ? 17 : 21,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        width: layout.compact ? 26 : 30,
                        height: layout.compact ? 26 : 30,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(icon,
                            size: layout.compact ? 15 : 17, color: color),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class ReportMobileSummary extends StatelessWidget {
  const ReportMobileSummary({
    required this.historicalAggregates,
    required this.monthlyValues,
    required this.historicalColors,
    required this.monthlyColors,
    required this.labels,
    super.key,
  });

  final ReportAggregates historicalAggregates;
  final List<String> monthlyValues;
  final ({Color foreground, Color background}) historicalColors;
  final ({Color foreground, Color background}) monthlyColors;
  final List<String> labels;

  @override
  Widget build(BuildContext context) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.35,
        children: [
          _ReportMobileKpi(
              labels[0],
              '\$${historicalAggregates.historicalSales.toStringAsFixed(2)}',
              Icons.payments_outlined,
              historicalColors),
          _ReportMobileKpi(
              labels[1],
              '\$${historicalAggregates.totalReceivable.toStringAsFixed(2)}',
              Icons.account_balance_wallet_outlined,
              historicalColors),
          _ReportMobileKpi(
              labels[2],
              '${historicalAggregates.historicalNailPolish}',
              Icons.brush_outlined,
              historicalColors),
          _ReportMobileKpi(labels[3], monthlyValues[0], Icons.payments_outlined,
              monthlyColors),
          _ReportMobileKpi(labels[4], monthlyValues[1],
              Icons.check_circle_outline, monthlyColors),
          _ReportMobileKpi(
              labels[5], monthlyValues[2], Icons.schedule, monthlyColors),
        ],
      );
}

class _ReportMobileKpi extends StatelessWidget {
  const _ReportMobileKpi(this.title, this.value, this.icon, this.colors);

  final String title;
  final String value;
  final IconData icon;
  final ({Color foreground, Color background}) colors;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.transparent),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: context.hg.mutedText,
                    fontSize: 12,
                    height: 1.15,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 9),
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 25),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: colors.foreground,
                              fontSize: 17,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                          color: colors.foreground.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(8)),
                      child: Icon(icon, size: 13, color: colors.foreground),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
