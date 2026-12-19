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
