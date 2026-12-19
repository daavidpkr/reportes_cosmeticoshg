import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/diagnostic_logger.dart';
import '../services/document_download_service.dart';
import '../services/invoice_sequence_checker.dart';
import '../theme/hg_theme.dart';

typedef InvoiceSequenceLoader = Future<InvoiceSequenceCheckResult> Function();

class InvoiceSequenceVerificationDialog extends StatefulWidget {
  const InvoiceSequenceVerificationDialog({
    required this.loader,
    this.onOpenReport,
    super.key,
  });

  final InvoiceSequenceLoader loader;
  final ValueChanged<String>? onOpenReport;

  @override
  State<InvoiceSequenceVerificationDialog> createState() =>
      _InvoiceSequenceVerificationDialogState();
}

class _InvoiceSequenceVerificationDialogState
    extends State<InvoiceSequenceVerificationDialog> {
  InvoiceSequenceCheckResult? _result;
  Object? _error;
  bool _loading = true;
  int _loadToken = 0;
  String _query = '';
  final Set<int> _expanded = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    if (!mounted) return;
    setState(() {
      _loading = true;
      _result = null;
      _error = null;
    });
    try {
      final result = await widget.loader().timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw TimeoutException(
              'La verificación no respondió dentro del tiempo esperado.',
            ),
          );
      if (!mounted || token != _loadToken) return;
      setState(() => _result = result);
    } catch (error) {
      final stackTrace = StackTrace.current;
      unawaited(DiagnosticLogger.instance.error(
        'Verificación de facturas',
        'No se pudo completar la verificación.',
        code: error is TimeoutException
            ? 'invoice_verification_timeout'
            : 'invoice_verification_failed',
        error: error,
        stackTrace: stackTrace,
      ));
      if (!mounted || token != _loadToken) return;
      setState(() => _error = error);
    } finally {
      if (mounted && token == _loadToken) setState(() => _loading = false);
    }
  }

  String _errorLabel(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socket') ||
            text.contains('network') ||
            text.contains('connection') ||
            text.contains('timeout')
        ? 'Sin conexión. Comprueba tu conexión a internet.'
        : 'No fue posible verificar las facturas.';
  }

  String _missingText(InvoiceSequenceCheckResult result) {
    final lines = <String>[];
    for (final interval in result.missingIntervals) {
      if (_expanded.contains(interval.start) && interval.length <= 500) {
        lines.addAll(expandInvoiceSequenceInterval(interval)
            .map((value) => formatInvoiceSequence(value, result.displayWidth)));
      } else {
        final start =
            formatInvoiceSequence(interval.start, result.displayWidth);
        final end = formatInvoiceSequence(interval.end, result.displayWidth);
        lines.add(interval.start == interval.end ? start : '$start–$end');
      }
    }
    return lines.join('\n');
  }

  Future<void> _copyOrDownload({required bool download}) async {
    final result = _result;
    if (result == null) return;
    final content = _missingText(result);
    if (content.isEmpty) return;
    try {
      if (!download) {
        await Clipboard.setData(ClipboardData(text: content));
      } else {
        await DocumentDownloadService().save(
          bytes: Uint8List.fromList(content.codeUnits),
          fileName: 'facturas-faltantes.txt',
          mimeType: 'text/plain',
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(download ? 'TXT descargado.' : 'Resultado copiado.'),
        ));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo exportar el resultado: $error')),
        );
      }
    }
  }

  Widget _metric(String label, String value) => SizedBox(
        width: 140,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(fontSize: 11, color: context.hg.mutedText)),
            const SizedBox(height: 2),
            Text(value,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ]),
        ),
      );

  Widget _section(String title, List<String> values,
      {bool reportLinks = false}) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$title (${values.length})',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ...values.take(100).map((value) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(value),
                trailing: reportLinks && widget.onOpenReport != null
                    ? TextButton(
                        onPressed: () => widget.onOpenReport!(value),
                        child: const Text('Ver en reporte'),
                      )
                    : null,
              )),
          if (values.length > 100)
            Text('Se muestran 100 de ${values.length}.',
                style: TextStyle(color: context.hg.mutedText)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 760),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Verificar facturas'),
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close))
            ],
          ),
          body: _loading
              ? const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Cargando verificación…'),
                ]))
              : _error != null
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_errorLabel(_error!)),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reintentar')),
                    ]))
                  : result == null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                  'La verificación no devolvió resultados.'),
                              const SizedBox(height: 10),
                              FilledButton.icon(
                                onPressed: _load,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        )
                      : _content(result),
        ),
      ),
    );
  }

  Widget _content(InvoiceSequenceCheckResult result) {
    if (result.isEmpty) {
      return const Center(
          child:
              Text('No hay facturas registradas en la organización activa.'));
    }
    final complete = result.missingCount == 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: complete
                ? context.hg.positiveContainer
                : context.hg.warningContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            Icon(
                complete
                    ? Icons.check_circle_outline
                    : Icons.warning_amber_outlined,
                color: complete ? context.hg.positive : context.hg.warning),
            const SizedBox(width: 10),
            Expanded(
                child: Text(
                    complete
                        ? 'Secuencia completa'
                        : 'Se encontraron ${result.missingCount} faltantes',
                    style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        ),
        const SizedBox(height: 10),
        Text(
            'Se analizó únicamente el secuencial disponible; no se encontró una serie verificable separada.',
            style: TextStyle(color: context.hg.mutedText)),
        Wrap(children: [
          _metric('Primera factura', result.firstReference ?? '—'),
          _metric('Última factura', result.lastReference ?? '—'),
          _metric('Esperados', '${result.expectedCount}'),
          _metric('Encontrados', '${result.foundCount}'),
          _metric('Faltantes', '${result.missingCount}'),
          _metric('Duplicados', '${result.duplicateCount}'),
        ]),
        if (result.missingIntervals.isNotEmpty) ...[
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
                labelText: 'Buscar faltante',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder()),
            onChanged: (value) => setState(() => _query = value.trim()),
          ),
          Row(children: [
            Text('${result.missingIntervals.length} intervalo(s)',
                style: TextStyle(color: context.hg.mutedText)),
            const Spacer(),
            IconButton(
                tooltip: 'Copiar resultado',
                onPressed: () => _copyOrDownload(download: false),
                icon: const Icon(Icons.copy_outlined)),
            IconButton(
                tooltip: 'Descargar TXT',
                onPressed: () => _copyOrDownload(download: true),
                icon: const Icon(Icons.download_outlined)),
          ]),
          ...result.missingIntervals
              .asMap()
              .entries
              .where((entry) {
                final interval = entry.value;
                final text =
                    '${formatInvoiceSequence(interval.start, result.displayWidth)}–${formatInvoiceSequence(interval.end, result.displayWidth)}';
                return _query.isEmpty || text.contains(_query);
              })
              .take(100)
              .map((entry) {
                final interval = entry.value;
                final expanded = _expanded.contains(interval.start);
                return Card(
                  child: ExpansionTile(
                    title: Text(interval.start == interval.end
                        ? formatInvoiceSequence(
                            interval.start, result.displayWidth)
                        : '${formatInvoiceSequence(interval.start, result.displayWidth)}–${formatInvoiceSequence(interval.end, result.displayWidth)}'),
                    subtitle: Text('${interval.length} secuencial(es)'),
                    initiallyExpanded: expanded,
                    onExpansionChanged: (value) => setState(() => value
                        ? _expanded.add(interval.start)
                        : _expanded.remove(interval.start)),
                    children: interval.length <= 500 && expanded
                        ? [
                            Padding(
                                padding: const EdgeInsets.all(12),
                                child: SelectableText(
                                    expandInvoiceSequenceInterval(interval)
                                        .map((value) => formatInvoiceSequence(
                                            value, result.displayWidth))
                                        .join('\n')))
                          ]
                        : const [],
                  ),
                );
              }),
        ],
        _section(
            'Consistencia · maestros sin reporte', result.masterWithoutReport),
        _section(
            'Consistencia · reporte sin maestro', result.reportWithoutMaster,
            reportLinks: true),
        _section('Secuenciales duplicados', result.duplicateReferences),
        _section('Referencias inválidas', result.invalidReferences),
        const SizedBox(height: 12),
        Text('Última verificación: ${result.checkedAt.toLocal()}',
            style: TextStyle(color: context.hg.mutedText, fontSize: 12)),
      ]),
    );
  }
}
