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
                  fontSize: layout.compact ? 16 : 18,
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
    final sales = _money(monthlyValues[0]);
    final collected = _money(monthlyValues[1]);
    final ratio = sales <= 0 ? 0.0 : (collected / sales).clamp(0.0, 1.0);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF482232), Color(0xFF2F1F38)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: const Color(0xFF5A3A50)),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                  child: Text('Ventas del mes',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: .78),
                          fontSize: 12.5))),
              TextButton(
                onPressed: onToggleDetail,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: .78),
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(showDetail ? 'Ocultar detalle' : 'Ver detalle'),
              ),
            ]),
            const SizedBox(height: 3),
            Text(monthlyValues[0],
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 33,
                    fontWeight: FontWeight.w700)),
            if (showDetail) ...[
              const SizedBox(height: 12),
              ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 9,
                      backgroundColor: const Color(0xFFD4AC5B),
                      valueColor:
                          const AlwaysStoppedAnimation(Color(0xFF72B88A)))),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: _splitValue('Cobrado · ${(ratio * 100).round()}%',
                        monthlyValues[1], const Color(0xFF72B88A))),
                Expanded(
                    child: _splitValue(
                        'Por cobrar · ${((1 - ratio) * 100).round()}%',
                        monthlyValues[2],
                        const Color(0xFFD4AC5B),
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
                color: const Color(0xFF251C26),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF493A49))),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Histórico',
                      style: TextStyle(
                          color: Color(0xFFBBAFBA),
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Row(children: [
                    _historyValue(
                        context,
                        _formatMoney(historicalAggregates.historicalSales),
                        'Ventas'),
                    _historyValue(
                        context,
                        _formatMoney(historicalAggregates.totalReceivable),
                        'Por cobrar'),
                    _historyValue(
                        context,
                        _formatCount(historicalAggregates.historicalNailPolish),
                        'Esmaltes'),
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
  Widget _splitValue(String label, String value, Color color,
          {bool right = false}) =>
      Column(
          crossAxisAlignment:
              right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
            Text(value,
                style: TextStyle(
                    color: color, fontSize: 18, fontWeight: FontWeight.w700))
          ]);
  Widget _historyValue(BuildContext context, String value, String label) =>
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value,
            style: const TextStyle(
                color: Color(0xFFD4AC5B),
                fontSize: 16,
                fontWeight: FontWeight.w700)),
        Text(label,
            style: const TextStyle(color: Color(0xFFBBAFBA), fontSize: 11))
      ]));
}
