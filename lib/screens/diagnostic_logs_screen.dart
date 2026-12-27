import 'dart:async';
import 'dart:convert';
// ignore_for_file: curly_braces_in_flow_control_structures

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/diagnostic_logger.dart';
import '../services/document_download_service.dart';
import '../theme/hg_theme.dart';
import '../widgets/hg_menu_widgets.dart';

class DiagnosticLogsScreen extends StatefulWidget {
  const DiagnosticLogsScreen({super.key, this.entriesForTesting});

  // Only widget tests provide fixtures. Production routes use the persisted
  // DiagnosticLogger instance and never pass this value.
  final List<DiagnosticLogEntry>? entriesForTesting;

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
    _loading = widget.entriesForTesting == null;
    if (widget.entriesForTesting == null) {
      _subscription = _logger.changes.listen((_) {
        if (mounted) setState(() {});
      });
    }
    _load();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.entriesForTesting != null) {
      return;
    }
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

  List<DiagnosticLogEntry> get _sourceEntries =>
      widget.entriesForTesting ?? _logger.entries;

  List<DiagnosticLogEntry> get _filtered {
    final q = _search.text.trim().toLowerCase();
    return _sourceEntries.where((entry) {
      if (_severity != null && entry.severity != _severity) return false;
      if (_module != null && entry.module != _module) return false;
      if (_range != null &&
          (entry.lastSeen.isBefore(_range!.start) ||
              entry.lastSeen.isAfter(_range!.end))) return false;
      return q.isEmpty ||
          '${entry.message} ${entry.module} ${entry.code ?? ''} ${entry.solution}'
              .toLowerCase()
              .contains(q);
    }).toList();
  }

  Future<void> _copy(String value, String message) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _download() async {
    try {
      final now = DateTime.now();
      final saved = await DocumentDownloadService().save(
          bytes: Uint8List.fromList(utf8.encode(_logger.exportText(_filtered))),
          fileName: 'diagnostico_cosmeticos_hg_${_stamp(now)}.txt',
          mimeType: 'text/plain; charset=utf-8');
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(saved.confirmationMessage)));
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No se pudo exportar el diagnóstico: $error')));
    }
  }

  String _stamp(DateTime v) =>
      '${v.year.toString().padLeft(4, '0')}${v.month.toString().padLeft(2, '0')}${v.day.toString().padLeft(2, '0')}_${v.hour.toString().padLeft(2, '0')}${v.minute.toString().padLeft(2, '0')}';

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
                    ])) ??
        false;
    if (confirmed) await _logger.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: const Center(child: CircularProgressIndicator()));
    if (_error != null)
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('No se pudieron leer los logs.'),
            TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'))
          ])));
    final entries = _filtered;
    final recent = _sourceEntries.where((e) =>
        e.lastSeen.isAfter(DateTime.now().subtract(const Duration(hours: 24))));
    final errors = recent
        .where((e) =>
            e.severity == DiagnosticSeverity.error ||
            e.severity == DiagnosticSeverity.critical)
        .length;
    final warnings =
        recent.where((e) => e.severity == DiagnosticSeverity.warning).length;
    final modules = _sourceEntries.map((e) => e.module).toSet().toList()
      ..sort();
    final colors = context.hg;
    return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: RefreshIndicator(
                        onRefresh: _load,
                        child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverPadding(
                                padding: const EdgeInsets.all(22),
                                sliver: SliverList(
                                  delegate: SliverChildListDelegate([
                                    const Text('Logs y diagnóstico',
                                        style: TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text(
                                        'Errores y avisos guardados en este dispositivo',
                                        style: TextStyle(
                                            color: colors.mutedText,
                                            fontSize: 13)),
                                    const SizedBox(height: 12),
                                    _summary(context, errors, warnings,
                                        recent.length),
                                    const SizedBox(height: 12),
                                    TextField(
                                        controller: _search,
                                        onChanged: (_) => setState(() {}),
                                        decoration: const InputDecoration(
                                            prefixIcon: Icon(Icons.search),
                                            hintText:
                                                'Buscar en los diagnósticos')),
                                    const SizedBox(height: 8),
                                    Wrap(spacing: 7, runSpacing: 7, children: [
                                      for (final value in <DiagnosticSeverity?>[
                                        null,
                                        ...DiagnosticSeverity.values
                                      ])
                                        ChoiceChip(
                                            label:
                                                Text(value?.label ?? 'Todas'),
                                            selected: _severity == value,
                                            onSelected: (_) => setState(
                                                () => _severity = value))
                                    ]),
                                    const SizedBox(height: 10),
                                    Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: [
                                          HgSelectButton<String?>(
                                              value: _module,
                                              hint: const Text('Origen'),
                                              items: [
                                                const DropdownMenuItem(
                                                    value: null,
                                                    child: Text('Todos')),
                                                ...modules.map((value) =>
                                                    DropdownMenuItem(
                                                        value: value,
                                                        child: Text(value)))
                                              ],
                                              onChanged: (value) => setState(
                                                  () => _module = value)),
                                          OutlinedButton.icon(
                                              onPressed: _pickRange,
                                              icon:
                                                  const Icon(Icons.date_range),
                                              label: Text(_range == null
                                                  ? 'Fecha'
                                                  : 'Rango')),
                                          OutlinedButton.icon(
                                              onPressed: () => _copy(
                                                  _logger.exportText(entries),
                                                  'Diagnóstico copiado'),
                                              icon: const Icon(Icons.copy),
                                              label:
                                                  const Text('Copiar todos')),
                                          OutlinedButton.icon(
                                              onPressed: _download,
                                              icon: const Icon(Icons.download),
                                              label:
                                                  const Text('Descargar TXT')),
                                          TextButton.icon(
                                              onPressed: _delete,
                                              icon: const Icon(
                                                  Icons.delete_outline),
                                              label:
                                                  const Text('Eliminar logs'))
                                        ]),
                                    const SizedBox(height: 8),
                                    Text(
                                        '${entries.length} registros${_sourceEntries.isEmpty ? '' : ' · más antiguo: ${_sourceEntries.last.lastSeen.toLocal()}'}',
                                        style: TextStyle(
                                            color: colors.mutedText,
                                            fontSize: 12)),
                                    const SizedBox(height: 9),
                                    if (entries.isEmpty)
                                      Padding(
                                          padding: const EdgeInsets.all(36),
                                          child: Center(
                                              child: Text(
                                                  'No hay registros para mostrar.',
                                                  style: TextStyle(
                                                      color:
                                                          colors.mutedText))))
                                    else
                                      const SizedBox.shrink(),
                                  ]),
                                ),
                              ),
                              if (entries.isNotEmpty)
                                SliverPadding(
                                  padding:
                                      const EdgeInsets.fromLTRB(22, 0, 22, 0),
                                  sliver: SliverList.builder(
                                    itemCount: entries.length,
                                    itemBuilder: (context, index) =>
                                        _card(entries[index]),
                                  ),
                                ),
                              const SliverPadding(
                                padding: EdgeInsets.only(bottom: 22),
                              ),
                            ]))))));
  }

  Widget _summary(BuildContext context, int errors, int warnings, int total) =>
      LayoutBuilder(builder: (context, constraints) {
        final metrics = [
          _metric(context, 'Errores (24 h)', errors, context.hg.danger),
          _metric(context, 'Advertencias (24 h)', warnings, context.hg.warning),
          _metric(context, 'Registros (24 h)', total, context.hg.plum),
        ];
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < metrics.length; i++) ...[
                metrics[i],
                if (i < metrics.length - 1) const SizedBox(height: 10),
              ],
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < metrics.length; i++) ...[
              Expanded(child: metrics[i]),
              if (i < metrics.length - 1) const SizedBox(width: 10),
            ],
          ],
        );
      });
  Widget _metric(BuildContext context, String label, int value, Color color) =>
      Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
              color: context.hg.panel,
              border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(16)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
                height: 4,
                width: double.infinity,
                child: ColoredBox(color: color)),
            Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$value',
                          style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              color: color)),
                      Text(label,
                          style: TextStyle(
                              color: context.hg.mutedText, fontSize: 12))
                    ]))
          ]));
  Widget _card(DiagnosticLogEntry entry) {
    final color = _color(context, entry.severity);
    return Container(
        margin: const EdgeInsets.only(bottom: 9),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: DecoratedBox(
                decoration: BoxDecoration(
                    color: context.hg.panel,
                    border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant)),
                child: Stack(children: [
                  InkWell(
                    onTap: () => _detail(entry),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 13, 13, 13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LayoutBuilder(builder: (context, constraints) {
                            final badge = Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 2),
                                decoration: BoxDecoration(
                                    border: Border.all(color: color),
                                    borderRadius: BorderRadius.circular(99)),
                                child: Text(entry.severity.label,
                                    style: TextStyle(
                                        color: color,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700)));
                            final module = Text(entry.module,
                                style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700));
                            final date = Text(_when(entry.lastSeen),
                                style: TextStyle(
                                    color: context.hg.mutedText, fontSize: 12));
                            if (constraints.maxWidth < 420) {
                              return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      badge,
                                      const SizedBox(width: 8),
                                      Expanded(child: module)
                                    ]),
                                    const SizedBox(height: 4),
                                    date
                                  ]);
                            }
                            return Row(children: [
                              badge,
                              const SizedBox(width: 8),
                              Expanded(child: module),
                              date
                            ]);
                          }),
                          const SizedBox(height: 6),
                          Text(entry.message,
                              style: const TextStyle(
                                  fontSize: 13.5, height: 1.45)),
                          if (entry.repetitions > 1)
                            Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                    'Se repitió ${entry.repetitions} veces',
                                    style: TextStyle(
                                        color: context.hg.gold, fontSize: 12)))
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: 5,
                      child: ColoredBox(color: color)),
                ]))));
  }

  Color _color(BuildContext context, DiagnosticSeverity value) =>
      switch (value) {
        DiagnosticSeverity.info => Theme.of(context).colorScheme.primary,
        DiagnosticSeverity.warning => context.hg.warning,
        DiagnosticSeverity.error => context.hg.danger,
        DiagnosticSeverity.critical => context.hg.plum
      };
  String _when(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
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
