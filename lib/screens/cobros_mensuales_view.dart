import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/diagnostic_logger.dart';
import '../services/supabase_reportes_service.dart';
import '../theme/hg_theme.dart';

class CobrosMensualesView extends StatefulWidget {
  const CobrosMensualesView({super.key, this.service, this.loader});

  final SupabaseReportesService? service;
  // Controlled fixtures may inject the same summary boundary in widget tests;
  // production routes leave this null and use SupabaseReportesService.
  final Future<ReportesMensualesResumen> Function()? loader;

  @override
  State<CobrosMensualesView> createState() => _CobrosMensualesViewState();
}

class _CobrosMensualesViewState extends State<CobrosMensualesView> {
  late Future<ReportesMensualesResumen> _resumen;

  @override
  void initState() {
    super.initState();
    _resumen = _cargar();
  }

  Future<ReportesMensualesResumen> _cargar() async {
    final resumen = await (widget.loader?.call() ??
        (widget.service ?? SupabaseReportesService())
            .obtenerReportesMensualesResumen());
    final monthlyTotal = resumen.meses.fold<double>(
      0,
      (sum, month) => sum + month.valorPorCobrar,
    );
    final difference =
        ((resumen.totalPorCobrar - monthlyTotal) * 100).round() / 100;
    if (difference != 0) {
      unawaited(DiagnosticLogger.instance.warning(
        'Reportes mensuales',
        'El total por cobrar no coincide con la suma mensual.',
        code: 'MONTHLY_RECEIVABLE_MISMATCH',
        context: {
          'total_calculado': resumen.totalPorCobrar,
          'suma_mensual': monthlyTotal,
          'diferencia': difference,
          'cantidad_meses': resumen.meses.length,
          'cantidad_facturas': resumen.facturasImplicadas,
        },
      ));
    }
    return resumen;
  }

  Future<void> _actualizar() async {
    final consulta = _cargar();
    setState(() => _resumen = consulta);
    await consulta;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ReportesMensualesResumen>(
        future: _resumen,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _EstadoError(error: snapshot.error, actualizar: _actualizar);
          }
          return RefreshIndicator(
            onRefresh: _actualizar,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final resumen =
                    snapshot.data ?? const ReportesMensualesResumen.empty();
                if (constraints.maxWidth < 800) {
                  return _MonthlyMobileView(resumen: resumen);
                }
                final content = _MonthlyDesktopView(resumen: resumen);
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                  children: [
                    Text(
                      'Reportes mensuales',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Resumen histórico de ventas y cartera pendiente por mes.',
                      style: TextStyle(color: context.hg.mutedText),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: content,
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      );
}

class _MonthlyDesktopView extends StatefulWidget {
  const _MonthlyDesktopView({required this.resumen});

  final ReportesMensualesResumen resumen;

  @override
  State<_MonthlyDesktopView> createState() => _MonthlyDesktopViewState();
}

class _MonthlyDesktopViewState extends State<_MonthlyDesktopView> {
  // The height is composed from the existing chart layout: card padding,
  // heading, plot, monthly summary and bottom padding. The plot itself is
  // flexible so the summary always remains inside the card.
  static const _monthlyCardsHeight = 380.0;

  String? _selectedId;
  List<VentaMensual>? _sortedMonths;
  final ScrollController _monthlyTableController = ScrollController();
  final Map<String, GlobalKey> _monthlyRowKeys = <String, GlobalKey>{};

  List<VentaMensual> get _months => _sortedMonths ??= [...widget.resumen.meses]
    ..sort((a, b) => a.id.compareTo(b.id));

  @override
  void didUpdateWidget(covariant _MonthlyDesktopView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.resumen, widget.resumen)) _sortedMonths = null;
  }

  @override
  void dispose() {
    _monthlyTableController.dispose();
    super.dispose();
  }

  void _selectMonth(String id) {
    setState(() => _selectedId = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rowContext = _monthlyRowKeys[id]?.currentContext;
      if (rowContext != null) {
        Scrollable.ensureVisible(
          rowContext,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: .5,
        );
      }
    });
  }

  VentaMensual? get _selected {
    final months = _months;
    if (months.isEmpty) return null;
    return months.firstWhere(
      (month) => month.id == _selectedId,
      orElse: () => months.last,
    );
  }

  String _percent(double collected, double sales) =>
      sales <= 0 ? '0%' : '${(collected / sales * 100).round()}%';

  @override
  Widget build(BuildContext context) {
    final months = _months;
    final collected = math.max(
        0.0, widget.resumen.totalVentas - widget.resumen.totalPorCobrar);
    final ratio = widget.resumen.totalVentas <= 0
        ? 0.0
        : (collected / widget.resumen.totalVentas).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
              child: _monthlyKpi(
                  'Total de ventas',
                  _formatMoney(widget.resumen.totalVentas),
                  '${months.length} meses')),
          const SizedBox(width: 10),
          Expanded(
              child: _monthlyKpi('Cobrado', _formatMoney(collected),
                  '${(ratio * 100).round()}% de las ventas',
                  dot: context.hg.positive)),
          const SizedBox(width: 10),
          Expanded(
              child: _monthlyKpi(
                  'Total por cobrar',
                  _formatMoney(widget.resumen.totalPorCobrar),
                  '${((1 - ratio) * 100).round()}% de las ventas',
                  dot: context.hg.warning)),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              flex: 5,
              child: SizedBox(
                  height: _monthlyCardsHeight, child: _chart(context, months))),
          const SizedBox(width: 12),
          Expanded(
              flex: 4,
              child: SizedBox(
                  height: _monthlyCardsHeight, child: _table(context, months))),
        ]),
      ],
    );
  }

  Widget _monthlyKpi(String label, String value, String detail, {Color? dot}) =>
      Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: context.hg.panel,
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (dot != null) ...[
              Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                      color: dot, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 7),
            ],
            Text(label,
                style: TextStyle(color: context.hg.mutedText, fontSize: 12.5)),
          ]),
          const SizedBox(height: 3),
          Text(value,
              style:
                  const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
          Text(detail,
              style: TextStyle(color: context.hg.mutedText, fontSize: 12)),
        ]),
      );

  Widget _chart(BuildContext context, List<VentaMensual> months) {
    final maxValue = months.fold<double>(
        0, (max, month) => math.max(max, month.valorVentas));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: context.hg.panel,
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(
              child: Text('Ventas por mes',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          _legend(context.hg.positive, 'Cobrado'),
          const SizedBox(width: 10),
          _legend(context.hg.warning, 'Por cobrar'),
        ]),
        const SizedBox(height: 12),
        Expanded(
          child: months.isEmpty
              ? Center(
                  child: Text('No hay datos mensuales disponibles.',
                      style: TextStyle(color: context.hg.mutedText)))
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final month in months) _chartBar(month, maxValue)
                  ],
                ),
        ),
        const SizedBox(height: 12),
        if (_selected case final selected?)
          SizedBox(height: 68, child: _monthlyDetail(selected)),
      ]),
    );
  }

  Widget _chartBar(VentaMensual month, double maxValue) {
    final selected = month.id == _selected?.id;
    final totalHeight =
        maxValue <= 0 ? 0.0 : 205 * month.valorVentas / maxValue;
    final receivableHeight = month.valorVentas <= 0
        ? 0.0
        : totalHeight *
            (month.valorPorCobrar / month.valorVentas).clamp(0.0, 1.0);
    return Expanded(
      child: Tooltip(
        message:
            '${month.nombre}\nVentas ${_formatMoney(month.valorVentas)}\nCobrado ${_formatMoney(math.max(0.0, month.valorVentas - month.valorPorCobrar))}\nPor cobrar ${_formatMoney(month.valorPorCobrar)}',
        preferBelow: false,
        child: GestureDetector(
          onTap: () => _selectMonth(month.id),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SizedBox(
                height: 205,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: 24,
                    height: totalHeight,
                    decoration: BoxDecoration(
                      color: context.hg.positive,
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(5)),
                      border: selected
                          ? Border.all(color: context.hg.lilac, width: 2)
                          : null,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        height: receivableHeight,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: context.hg.warning,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(_shortMonthName(month),
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      color:
                          selected ? context.hg.lilac : context.hg.mutedText)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _monthlyDetail(VentaMensual month) {
    final collected = math.max(0.0, month.valorVentas - month.valorPorCobrar);
    return Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
            color: context.hg.tableHeader,
            borderRadius: BorderRadius.circular(13)),
        child: Row(children: [
          _detailValue('Mes', month.nombre),
          _detailValue('Ventas', _formatMoney(month.valorVentas)),
          _detailValue('Cobrado',
              '${_formatMoney(collected)} · ${_percent(collected, month.valorVentas)}'),
          _detailValue('Por cobrar', _formatMoney(month.valorPorCobrar)),
        ]));
  }

  Widget _detailValue(String label, String value) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(color: context.hg.mutedText, fontSize: 10.5)),
        const SizedBox(height: 2),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))
      ]));

  Widget _table(BuildContext context, List<VentaMensual> months) => Container(
        decoration: BoxDecoration(
            color: context.hg.panel,
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Padding(
              padding: EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Text('Detalle por mes',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          Container(
              color: context.hg.tableHeader,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: const Row(children: [
                Expanded(child: Text('Mes')),
                Expanded(child: Text('Ventas', textAlign: TextAlign.right)),
                Expanded(child: Text('Por cobrar', textAlign: TextAlign.right)),
                SizedBox(
                    width: 60, child: Text('%', textAlign: TextAlign.right))
              ])),
          if (months.isEmpty)
            const Expanded(
                child:
                    Center(child: Text('No hay datos mensuales disponibles.')))
          else
            Expanded(
              child: Scrollbar(
                controller: _monthlyTableController,
                thumbVisibility: true,
                child: ListView.builder(
                  key: const Key('monthly-detail-scroll'),
                  controller: _monthlyTableController,
                  padding: EdgeInsets.zero,
                  itemCount: months.length,
                  itemBuilder: (context, index) {
                    final month = months[months.length - index - 1];
                    final key = _monthlyRowKeys.putIfAbsent(
                        month.id, () => GlobalKey());
                    return KeyedSubtree(key: key, child: _tableRow(month));
                  },
                ),
              ),
            ),
          _tableTotal(),
        ]),
      );

  Widget _tableRow(VentaMensual month) {
    final selected = month.id == _selected?.id;
    final collected = math.max(0.0, month.valorVentas - month.valorPorCobrar);
    final percentage = month.valorVentas <= 0
        ? 0.0
        : (collected / month.valorVentas).clamp(0.0, 1.0).toDouble();
    return InkWell(
        onTap: () => _selectMonth(month.id),
        child: Container(
            color: selected ? context.hg.plum.withValues(alpha: .18) : null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(children: [
              Expanded(child: Text(month.nombre)),
              Expanded(
                  child: Text(_formatMoney(month.valorVentas),
                      textAlign: TextAlign.right)),
              Expanded(
                  child: Text(_formatMoney(month.valorPorCobrar),
                      textAlign: TextAlign.right)),
              SizedBox(
                  width: 78,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(_percent(collected, month.valorVentas),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                                color: context.hg.positive,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 3),
                        Container(
                            width: 62,
                            height: 4,
                            decoration: BoxDecoration(
                                color: context.hg.positiveContainer,
                                borderRadius: BorderRadius.circular(99)),
                            child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: percentage,
                                child: Container(
                                    decoration: BoxDecoration(
                                        color: context.hg.positive,
                                        borderRadius:
                                            BorderRadius.circular(99)))))
                      ]))
            ])));
  }

  Widget _tableTotal() => Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 13),
      decoration: BoxDecoration(
          border: Border(
              top: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant))),
      child: Row(children: [
        const Expanded(
            child:
                Text('Total', style: TextStyle(fontWeight: FontWeight.w700))),
        Expanded(
            child: Text(_formatMoney(widget.resumen.totalVentas),
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w700))),
        Expanded(
            child: Text(_formatMoney(widget.resumen.totalPorCobrar),
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w700))),
        const SizedBox(width: 60)
      ]));

  Widget _legend(Color color, String label) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11))
      ]);
}

String _formatMoney(double value) => '\$${value.toStringAsFixed(2)}';

String _shortMonthName(VentaMensual item) {
  const names = <String>[
    '',
    'Ene',
    'Feb',
    'Mar',
    'Abr',
    'May',
    'Jun',
    'Jul',
    'Ago',
    'Sep',
    'Oct',
    'Nov',
    'Dic'
  ];
  return item.mes >= 1 && item.mes <= 12 ? names[item.mes] : item.nombre;
}

class _EstadoError extends StatelessWidget {
  const _EstadoError({required this.error, required this.actualizar});

  final Object? error;
  final Future<void> Function() actualizar;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined,
                  color: context.hg.danger, size: 36),
              const SizedBox(height: 12),
              const Text('No se pudieron cargar los reportes mensuales.'),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: actualizar,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
}

class _MonthlyMobileView extends StatefulWidget {
  const _MonthlyMobileView({required this.resumen});

  final ReportesMensualesResumen resumen;

  @override
  State<_MonthlyMobileView> createState() => _MonthlyMobileViewState();
}

class _MonthlyMobileViewState extends State<_MonthlyMobileView> {
  int _selected = 0;
  List<VentaMensual>? _sortedMonths;

  List<VentaMensual> get _months =>
      _sortedMonths ??= [...widget.resumen.meses]..sort((a, b) {
          final left = a.anio * 100 + a.mes;
          final right = b.anio * 100 + b.mes;
          return left.compareTo(right);
        });

  @override
  void didUpdateWidget(covariant _MonthlyMobileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.resumen, widget.resumen)) _sortedMonths = null;
  }

  @override
  Widget build(BuildContext context) {
    final months = _months;
    if (_selected >= months.length) {
      _selected = months.isEmpty ? 0 : months.length - 1;
    }
    final collected =
        widget.resumen.totalVentas - widget.resumen.totalPorCobrar;
    final ratio = widget.resumen.totalVentas <= 0
        ? 0.0
        : (collected / widget.resumen.totalVentas).clamp(0.0, 1.0).toDouble();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 28),
      children: [
        const Text('Reportes mensuales',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        Text('Ventas y cartera pendiente por mes',
            style: TextStyle(color: context.hg.mutedText, fontSize: 13)),
        const SizedBox(height: 14),
        _kpi(
            context,
            'Total de ventas',
            _formatMoney(widget.resumen.totalVentas),
            '${months.length} meses',
            context.hg.plum),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: _kpi(
                  context,
                  'Cobrado',
                  _formatMoney(collected.clamp(0, double.infinity).toDouble()),
                  '${(ratio * 100).round()}% de las ventas',
                  context.hg.positive)),
          const SizedBox(width: 8),
          Expanded(
              child: _kpi(
                  context,
                  'Total por cobrar',
                  _formatMoney(widget.resumen.totalPorCobrar),
                  '${((1 - ratio).clamp(0, 1) * 100).round()}% de las ventas',
                  context.hg.warning)),
        ]),
        const SizedBox(height: 12),
        _chartCard(context, months),
        const SizedBox(height: 12),
        _tableCard(context, months),
      ],
    );
  }

  Widget _kpi(BuildContext context, String title, String value, String sub,
          Color color) =>
      Container(
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
        decoration: BoxDecoration(
            color: context.hg.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(color: context.hg.mutedText, fontSize: 12.5)),
          const SizedBox(height: 3),
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 22, fontWeight: FontWeight.w700)),
          Text(sub, style: TextStyle(color: context.hg.mutedText, fontSize: 11))
        ]),
      );

  Widget _chartCard(BuildContext context, List<VentaMensual> months) {
    final maxValue = months.fold<double>(
        0, (max, item) => item.valorVentas > max ? item.valorVentas : max);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
          color: context.hg.panel,
          borderRadius: BorderRadius.circular(18),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(
              child: Text('Ventas por mes',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          _legend(context.hg.positive, 'Cobrado'),
          const SizedBox(width: 9),
          _legend(context.hg.warning, 'Por cobrar')
        ]),
        const SizedBox(height: 14),
        if (months.isEmpty)
          Padding(
              padding: const EdgeInsets.all(22),
              child: Text('No hay datos mensuales disponibles.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.hg.mutedText)))
        else
          SizedBox(
              height: 205,
              child: LayoutBuilder(
                  builder: (context, box) => Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: months.asMap().entries.map((entry) {
                        final item = entry.value;
                        final sales = item.valorVentas <= 0
                            ? 0.0
                            : item.valorVentas / maxValue;
                        final receivable = item.valorVentas <= 0
                            ? 0.0
                            : item.valorPorCobrar / item.valorVentas;
                        final selected = entry.key == _selected;
                        return Expanded(
                            child: GestureDetector(
                                onTap: () =>
                                    setState(() => _selected = entry.key),
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 2),
                                    child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          Expanded(
                                              child: Align(
                                                  alignment:
                                                      Alignment.bottomCenter,
                                                  child: Container(
                                                      width: 24,
                                                      height: 180 * sales,
                                                      decoration: BoxDecoration(
                                                          color: selected
                                                              ? context.hg.plum
                                                              : context.hg.warning.withValues(
                                                                  alpha: .8),
                                                          borderRadius:
                                                              const BorderRadius.vertical(
                                                                  top: Radius.circular(
                                                                      5))),
                                                      child: Align(
                                                          alignment: Alignment
                                                              .topCenter,
                                                          child: FractionallySizedBox(
                                                              heightFactor:
                                                                  receivable.clamp(
                                                                      0, 1),
                                                              widthFactor: 1,
                                                              child: Container(decoration: BoxDecoration(color: context.hg.positive, borderRadius: const BorderRadius.vertical(top: Radius.circular(5))))))))),
                                          const SizedBox(height: 5),
                                          Text(_shortMonth(item),
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: selected
                                                      ? FontWeight.w700
                                                      : FontWeight.w400,
                                                  color: selected
                                                      ? context.hg.plum
                                                      : context.hg.mutedText))
                                        ]))));
                      }).toList()))),
        if (months.isNotEmpty) ...[
          const SizedBox(height: 12),
          _detail(context, months[_selected]),
        ],
      ]),
    );
  }

  Widget _legend(Color color, String label) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11))
      ]);
  Widget _detail(BuildContext context, VentaMensual item) {
    final collected =
        (item.valorVentas - item.valorPorCobrar).clamp(0, double.infinity);
    final pct =
        item.valorVentas <= 0 ? 0.0 : collected / item.valorVentas * 100;
    return Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(13)),
        child: Row(children: [
          _detailValue(context, 'Mes', item.nombre),
          _detailValue(context, 'Ventas', _formatMoney(item.valorVentas)),
          _detailValue(context, 'Cobrado',
              '${_formatMoney(collected.toDouble())} · ${pct.round()}%'),
          _detailValue(context, 'Por cobrar', _formatMoney(item.valorPorCobrar))
        ]));
  }

  Widget _detailValue(BuildContext context, String label, String value) =>
      Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(color: context.hg.mutedText, fontSize: 10.5)),
        const SizedBox(height: 2),
        Text(value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))
      ]));
  Widget _tableCard(BuildContext context, List<VentaMensual> months) =>
      Container(
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 4),
          decoration: BoxDecoration(
              color: context.hg.panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Detalle por mes',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            if (months.isEmpty)
              Padding(
                  padding: const EdgeInsets.all(22),
                  child: Text('No hay datos mensuales disponibles.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.hg.mutedText)))
            else
              ...months.asMap().entries.toList().reversed.map((entry) {
                final item = entry.value;
                final selected = entry.key == _selected;
                final collected = (item.valorVentas - item.valorPorCobrar)
                    .clamp(0, double.infinity);
                return InkWell(
                    onTap: () => setState(() => _selected = entry.key),
                    child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                            color: selected
                                ? context.hg.plum.withValues(alpha: .18)
                                : null,
                            border: Border(
                                top: BorderSide(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .outlineVariant))),
                        child: Row(children: [
                          Expanded(
                              child: Text(item.nombre,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600))),
                          Text(_formatMoney(item.valorVentas),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(width: 8),
                          Text(_formatMoney(item.valorPorCobrar),
                              style: TextStyle(color: context.hg.mutedText)),
                          const SizedBox(width: 8),
                          Text(_formatMoney(collected.toDouble()),
                              style: TextStyle(color: context.hg.positive))
                        ])));
              })
          ]));
  String _shortMonth(VentaMensual item) =>
      item.nombre.split(' ').first.substring(0, 3);
}
