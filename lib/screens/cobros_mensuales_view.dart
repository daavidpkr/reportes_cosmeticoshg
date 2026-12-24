import 'dart:async';

import 'package:flutter/material.dart';

import '../services/diagnostic_logger.dart';
import '../services/supabase_reportes_service.dart';
import '../theme/hg_theme.dart';

class CobrosMensualesView extends StatefulWidget {
  const CobrosMensualesView({super.key, this.service});

  final SupabaseReportesService? service;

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
    final resumen = await (widget.service ?? SupabaseReportesService())
        .obtenerReportesMensualesResumen();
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
                final content = constraints.maxWidth >= 800
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _ReportColumn.ventas(resumen)),
                          const SizedBox(width: 20),
                          Expanded(child: _ReportColumn.cartera(resumen)),
                        ],
                      )
                    : Column(
                        children: [
                          _ReportColumn.ventas(resumen),
                          const SizedBox(height: 20),
                          _ReportColumn.cartera(resumen),
                        ],
                      );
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

class _ReportColumn extends StatelessWidget {
  const _ReportColumn({required this.resumen, required this.ventas});

  factory _ReportColumn.ventas(ReportesMensualesResumen resumen) =>
      _ReportColumn(resumen: resumen, ventas: true);

  factory _ReportColumn.cartera(ReportesMensualesResumen resumen) =>
      _ReportColumn(resumen: resumen, ventas: false);

  final ReportesMensualesResumen resumen;
  final bool ventas;

  @override
  Widget build(BuildContext context) {
    final color = ventas ? context.hg.warning : context.hg.warning;
    final background = context.hg.warningContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(ventas ? Icons.trending_up : Icons.schedule, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ventas ? 'Total de ventas' : 'Total por cobrar',
                  style: TextStyle(
                    color: context.hg.mutedText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _formatMoney(
                    ventas ? resumen.totalVentas : resumen.totalPorCobrar),
                style: TextStyle(
                  color: color,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: context.hg.panel,
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: resumen.meses.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                    'No hay datos mensuales disponibles.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.hg.mutedText),
                  ),
                )
              : Column(
                  children: [
                    Container(
                      color: context.hg.tableHeader,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      child: const Row(
                        children: [
                          Expanded(
                              child: Text('Mes',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w700))),
                          Text('Valor',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    ...resumen.meses.map((month) => _MonthRow(
                          month: month,
                          ventas: ventas,
                        )),
                  ],
                ),
        ),
      ],
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.month, required this.ventas});

  final VentaMensual month;
  final bool ventas;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          border: Border(
            top:
                BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Expanded(child: Text(month.nombre)),
            Text(
              _formatMoney(ventas ? month.valorVentas : month.valorPorCobrar),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.hg.warning,
              ),
            ),
          ],
        ),
      );
}

String _formatMoney(double value) => '\$${value.toStringAsFixed(2)}';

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

  @override
  Widget build(BuildContext context) {
    final months = [...widget.resumen.meses]..sort((a, b) {
        final left = a.anio * 100 + a.mes;
        final right = b.anio * 100 + b.mes;
        return left.compareTo(right);
      });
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
            const Color(0xFFF5EFF4)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
              child: _kpi(
                  context,
                  'Cobrado',
                  _formatMoney(collected.clamp(0, double.infinity).toDouble()),
                  '${(ratio * 100).round()}% de las ventas',
                  const Color(0xFF72B88A))),
          const SizedBox(width: 8),
          Expanded(
              child: _kpi(
                  context,
                  'Total por cobrar',
                  _formatMoney(widget.resumen.totalPorCobrar),
                  '${((1 - ratio).clamp(0, 1) * 100).round()}% de las ventas',
                  const Color(0xFFD4AC5B))),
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
            color: const Color(0xFF251C26),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF493A49))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(color: Color(0xFFBBAFBA), fontSize: 12.5)),
          const SizedBox(height: 3),
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 22, fontWeight: FontWeight.w700)),
          Text(sub,
              style: const TextStyle(color: Color(0xFFBBAFBA), fontSize: 11))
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
