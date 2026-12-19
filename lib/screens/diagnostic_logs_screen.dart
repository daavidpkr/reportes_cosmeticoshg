import 'dart:async';
import 'dart:convert';
// ignore_for_file: curly_braces_in_flow_control_structures

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/diagnostic_logger.dart';
import '../services/document_download_service.dart';

class DiagnosticLogsScreen extends StatefulWidget {
  const DiagnosticLogsScreen({super.key});

  @override
  State<DiagnosticLogsScreen> createState() => _DiagnosticLogsScreenState();
}

class _DiagnosticLogsScreenState extends State<DiagnosticLogsScreen> {
  final _logger = DiagnosticLogger.instance;
  final _search = TextEditingController();
  StreamSubscription<void>? _subscription;
  DiagnosticSeverity? _severity;
  String? _module;
  DateTimeRange? _range;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _subscription = _logger.changes.listen((_) {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _logger.initialize();
      if (mounted) setState(() => _loading = false);
    } catch (error) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = error;
        });
    }
  }

  List<DiagnosticLogEntry> get _filtered {
    final query = _search.text.trim().toLowerCase();
    return _logger.entries.where((entry) {
      if (_severity != null && entry.severity != _severity) return false;
      if (_module != null && entry.module != _module) return false;
      if (_range != null &&
          (entry.lastSeen.isBefore(_range!.start) ||
              entry.lastSeen.isAfter(_range!.end))) return false;
      if (query.isEmpty) return true;
      return '${entry.message} ${entry.module} ${entry.code ?? ''} ${entry.solution}'
          .toLowerCase()
          .contains(query);
    }).toList();
  }

  Future<void> _copy(String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _download() async {
    try {
      final now = DateTime.now();
      final name = 'diagnostico_cosmeticos_hg_${_stamp(now)}.txt';
      final saved = await DocumentDownloadService().save(
        bytes: Uint8List.fromList(utf8.encode(_logger.exportText())),
        fileName: name,
        mimeType: 'text/plain; charset=utf-8',
      );
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(saved.confirmationMessage)));
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No se pudo exportar el diagnóstico: $error')));
    }
  }

  String _stamp(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}${value.month.toString().padLeft(2, '0')}${value.day.toString().padLeft(2, '0')}_${value.hour.toString().padLeft(2, '0')}${value.minute.toString().padLeft(2, '0')}';

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
                  title: const Text('Eliminar logs'),
                  content: const Text(
                      'Se eliminarán los registros locales de esta cuenta y organización.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Eliminar'))
                  ],
                )) ??
        false;
    if (confirmed) await _logger.clear();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _filtered;
    final modules = _logger.entries.map((e) => e.module).toSet().toList()
      ..sort();
    final last24 = DateTime.now().subtract(const Duration(hours: 24));
    final recent = _logger.entries.where((e) => e.lastSeen.isAfter(last24));
    final errors = recent
        .where((e) =>
            e.severity == DiagnosticSeverity.error ||
            e.severity == DiagnosticSeverity.critical)
        .length;
    final warnings =
        recent.where((e) => e.severity == DiagnosticSeverity.warning).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Logs y diagnóstico')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _errorView()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _summary(errors, warnings, recent.length),
                      const SizedBox(height: 12),
                      TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Buscar en los diagnósticos')),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        DropdownButton<DiagnosticSeverity?>(
                            value: _severity,
                            hint: const Text('Severidad'),
                            items: [
                              const DropdownMenuItem(
                                  value: null, child: Text('Todas')),
                              ...DiagnosticSeverity.values.map((v) =>
                                  DropdownMenuItem(
                                      value: v, child: Text(v.label)))
                            ],
                            onChanged: (v) => setState(() => _severity = v)),
                        DropdownButton<String?>(
                            value: _module,
                            hint: const Text('Origen'),
                            items: [
                              const DropdownMenuItem(
                                  value: null, child: Text('Todos')),
                              ...modules.map((v) =>
                                  DropdownMenuItem(value: v, child: Text(v)))
                            ],
                            onChanged: (v) => setState(() => _module = v)),
                        OutlinedButton.icon(
                            onPressed: _pickRange,
                            icon: const Icon(Icons.date_range),
                            label: Text(_range == null ? 'Fecha' : 'Rango')),
                      ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        OutlinedButton.icon(
                            onPressed: () => _copy(_logger.exportText(entries),
                                'Diagnóstico copiado'),
                            icon: const Icon(Icons.copy),
                            label: const Text('Copiar todos')),
                        OutlinedButton.icon(
                            onPressed: _download,
                            icon: const Icon(Icons.download),
                            label: const Text('Descargar TXT')),
                        TextButton.icon(
                            onPressed: _delete,
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Eliminar logs')),
                      ]),
                      const SizedBox(height: 8),
                      Text(
                          '${entries.length} registros${_logger.entries.isEmpty ? '' : ' · más antiguo: ${_logger.entries.last.lastSeen.toLocal()}'}',
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      if (entries.isEmpty)
                        const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(
                                child: Text('No hay registros para mostrar.'))),
                      ...entries.map((entry) => _card(entry)),
                    ],
                  )),
    );
  }

  Widget _summary(int errors, int warnings, int total) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _metric('Errores', '$errors', Colors.red),
            _metric('Advertencias', '$warnings', Colors.orange),
            _metric('Últimas 24 h', '$total', null)
          ])));
  Widget _metric(String label, String value, Color? color) => Column(children: [
        Text(value,
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.bold, color: color)),
        Text(label)
      ]);
  Widget _card(DiagnosticLogEntry entry) => Card(
      child: ListTile(
          isThreeLine: true,
          leading: Icon(_icon(entry.severity), color: _color(entry.severity)),
          title: Text('${entry.severity.label} · ${entry.module}'),
          subtitle: Text(
              '${entry.lastSeen.toLocal()}\n${entry.message}\nRepeticiones: ${entry.repetitions}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis),
          onTap: () => _detail(entry)));
  IconData _icon(DiagnosticSeverity value) => switch (value) {
        DiagnosticSeverity.info => Icons.info_outline,
        DiagnosticSeverity.warning => Icons.warning_amber_outlined,
        DiagnosticSeverity.error => Icons.error_outline,
        DiagnosticSeverity.critical => Icons.dangerous_outlined
      };
  Color _color(DiagnosticSeverity value) => switch (value) {
        DiagnosticSeverity.info => Colors.blue,
        DiagnosticSeverity.warning => Colors.orange,
        DiagnosticSeverity.error => Colors.red,
        DiagnosticSeverity.critical => Colors.deepPurple
      };
  Widget _errorView() => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('No se pudieron leer los logs.'),
        TextButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'))
      ]));
  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime.now().subtract(const Duration(days: 30)),
        lastDate: DateTime.now());
    if (range != null)
      setState(() => _range = DateTimeRange(
          start: range.start,
          end: range.end
              .add(const Duration(days: 1))
              .subtract(const Duration(milliseconds: 1))));
  }

  Future<void> _detail(DiagnosticLogEntry entry) async {
    await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
                title: Text(entry.module),
                content: SingleChildScrollView(
                    child: SelectableText(_logger.exportText([entry]))),
                actions: [
                  TextButton(
                      onPressed: () =>
                          _copy(_logger.exportText([entry]), 'Log copiado'),
                      child: const Text('Copiar log')),
                  TextButton(
                      onPressed: () =>
                          _copy(_logger.exportText(), 'Diagnóstico copiado'),
                      child: const Text('Copiar diagnóstico completo')),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cerrar'))
                ]));
  }
}
