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
    this.onToggleDetail,
    super.key,
  });

  final ReportResponsiveLayout layout;
  final ReportAggregates historicalAggregates;
  final List<String> monthlyValues;
  final ({Color foreground, Color background}) historicalColors;
  final ({Color foreground, Color background}) monthlyColors;
  final List<String> labels;
  final VoidCallback? onToggleDetail;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final cards = <Widget>[
            _ReportDesktopKpi(
              title: labels[0],
              value: _formatDesktopMoney(historicalAggregates.historicalSales),
              icon: Icons.payments_outlined,
              color: historicalColors.foreground,
              background: historicalColors.background,
              layout: layout,
            ),
            _ReportDesktopKpi(
              title: labels[1],
              value: _formatDesktopMoney(historicalAggregates.totalReceivable),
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
            ),
            _ReportDesktopKpi(
              title: labels[3],
              value: _formatDesktopMoneyString(monthlyValues[0]),
              icon: Icons.payments_outlined,
              color: monthlyColors.foreground,
              background: monthlyColors.background,
              layout: layout,
            ),
            _ReportDesktopKpi(
              title: labels[4],
              value: _formatDesktopMoneyString(monthlyValues[1]),
              icon: Icons.check_circle_outline,
              color: monthlyColors.foreground,
              background: monthlyColors.background,
              layout: layout,
            ),
            _ReportDesktopKpi(
              title: labels[5],
              value: _formatDesktopMoneyString(monthlyValues[2]),
              icon: Icons.schedule,
              color: monthlyColors.foreground,
              background: monthlyColors.background,
              layout: layout,
            ),
          ];
          if (constraints.maxWidth < 800) {
            return Column(
              key: const ValueKey('report-kpis'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  cards[i],
                  if (i != cards.length - 1) const SizedBox(height: 8),
                ],
              ],
            );
          }
          if (constraints.maxWidth >= 1100) {
            return SizedBox(
              key: const ValueKey('report-kpis'),
              height: 64,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: cards[i]),
                  ],
                ],
              ),
            );
          }
          return GridView.count(
            key: const ValueKey('report-kpis'),
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 2.65,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: cards,
          );
        },
      );
}

String _formatDesktopMoney(double value) =>
    '\$${value.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\\d)(?=(\\d{3})+\\.)'), (match) => '${match[1]},')}';

String _formatDesktopMoneyString(String value) {
  final parsed = double.tryParse(value.replaceAll(RegExp(r'[^0-9.-]'), ''));
  return parsed == null ? value : _formatDesktopMoney(parsed);
}

class _ReportDesktopKpi extends StatelessWidget {
  const _ReportDesktopKpi({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
    required this.layout,
  });

  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;
  final ReportResponsiveLayout layout;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 13),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 21,
                height: 1,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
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
    required this.showDetail,
    this.onToggleDetail,
    super.key,
  });

  final ReportAggregates historicalAggregates;
  final List<String> monthlyValues;
  final ({Color foreground, Color background}) historicalColors;
  final ({Color foreground, Color background}) monthlyColors;
  final List<String> labels;
  final bool showDetail;
  final VoidCallback? onToggleDetail;

  @override
  Widget build(BuildContext context) {
    const historicalSalesLabel = 'Total de ventas';
    const historicalReceivableLabel = 'Total por cobrar';
    const historicalNailPolishLabel = 'Total de esmaltes';
    final sales = _money(monthlyValues[0]);
    final collected = _money(monthlyValues[1]);
    final ratio = sales <= 0 ? 0.0 : (collected / sales).clamp(0.0, 1.0);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: dark
                  ? const [Color(0xFF482232), Color(0xFF2F1F38)]
                  : [
                      context.hg.financialSurface,
                      context.hg.financialSurfaceVariant
                    ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
                color: dark ? const Color(0xFF5A3A50) : context.hg.infoBorder),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                  child: Text('Ventas del mes',
                      style: TextStyle(
                          color: dark
                              ? Colors.white.withValues(alpha: .78)
                              : context.hg.mutedText,
                          fontSize: 12.5))),
              TextButton(
                onPressed: onToggleDetail,
                style: TextButton.styleFrom(
                  foregroundColor: dark
                      ? Colors.white.withValues(alpha: .78)
                      : context.hg.burgundy,
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(showDetail ? 'Ocultar detalle' : 'Ver detalle'),
              ),
            ]),
            const SizedBox(height: 3),
            Text(monthlyValues[0],
                style: TextStyle(
                    color: dark ? Colors.white : context.hg.burgundy,
                    fontSize: 33,
                    fontWeight: FontWeight.w700)),
            if (showDetail) ...[
              const SizedBox(height: 12),
              ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 9,
                      backgroundColor: context.hg.financialProgressTrack,
                      valueColor: AlwaysStoppedAnimation(
                          context.hg.financialProgressValue))),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: _splitValue(
                        context,
                        'Cobrado · ${(ratio * 100).round()}%',
                        monthlyValues[1],
                        context.hg.paidForeground)),
                Expanded(
                    child: _splitValue(
                        context,
                        'Por cobrar · ${((1 - ratio) * 100).round()}%',
                        monthlyValues[2],
                        context.hg.pendingForeground,
                        right: true)),
              ]),
            ],
          ]),
        ),
        if (showDetail) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
            decoration: BoxDecoration(
                color: context.hg.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Histórico',
                      style: TextStyle(
                          color: context.hg.mutedText,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Row(children: [
                    _historyValue(
                        context,
                        _formatMoney(historicalAggregates.historicalSales),
                        historicalSalesLabel),
                    _historyValue(
                        context,
                        _formatMoney(historicalAggregates.totalReceivable),
                        historicalReceivableLabel),
                    _historyValue(
                        context,
                        _formatCount(historicalAggregates.historicalNailPolish),
                        historicalNailPolishLabel),
                  ]),
                ]),
          ),
        ],
      ],
    );
  }

  double _money(String value) =>
      double.tryParse(value.replaceAll(RegExp(r'[^0-9.-]'), '')) ?? 0;
  String _formatMoney(double value) =>
      '\$${value.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]},')}';
  String _formatCount(int value) => value.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]},');
  Widget _splitValue(
          BuildContext context, String label, String value, Color color,
          {bool right = false}) =>
      Column(
          crossAxisAlignment:
              right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(color: context.hg.mutedText, fontSize: 12)),
            Text(value,
                style: TextStyle(
                    color: color, fontSize: 18, fontWeight: FontWeight.w700))
          ]);
  Widget _historyValue(BuildContext context, String value, String label) =>
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value,
            style: TextStyle(
                color: context.hg.gold,
                fontSize: 16,
                fontWeight: FontWeight.w700)),
        Text(label, style: TextStyle(color: context.hg.mutedText, fontSize: 11))
      ]));
}
