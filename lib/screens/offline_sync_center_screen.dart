import 'package:flutter/material.dart';
import '../services/offline_store.dart';
import '../services/offline_preparation_coordinator.dart';
import '../services/offline_storage_metrics.dart';
import '../services/server_connectivity_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OfflineSyncCenterScreen extends StatefulWidget {
  const OfflineSyncCenterScreen({this.onSync, this.preparation, super.key});

  final Future<void> Function()? onSync;
  final OfflinePreparationCoordinator? preparation;

  @override
  State<OfflineSyncCenterScreen> createState() =>
      _OfflineSyncCenterScreenState();
}

class _OfflineSyncCenterScreenState extends State<OfflineSyncCenterScreen> {
  List<OfflineOperation> _operations = const [];
  bool _loading = true;
  bool _syncing = false;
  bool _preparing = false;
  OfflinePreparationSnapshot? _preparationSnapshot;
  ServerConnectivityResult? _connectivity;
  OfflineStorageMetrics? _storage;

  @override
  void initState() {
    super.initState();
    _load();
    _loadPreparation();
    _checkRuntime();
  }

  Future<void> _checkRuntime() async {
    final connectivity = await ServerConnectivityService(
      client: Supabase.instance.client,
    ).check();
    final storage = await measureOfflineStorage();
    if (mounted) {
      setState(() {
        _connectivity = connectivity;
        _storage = storage;
      });
    }
  }

  Future<void> _loadPreparation() async {
    final coordinator = widget.preparation;
    if (coordinator == null) return;
    final snapshot = await coordinator.snapshot();
    if (mounted) setState(() => _preparationSnapshot = snapshot);
  }

  Future<void> _load() async {
    try {
      final operations = await OfflineOutbox.instance.all();
      if (mounted) setState(() => _operations = operations);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      await widget.onSync?.call();
      await _load();
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _prepare({required bool resume}) async {
    final coordinator = widget.preparation;
    if (coordinator == null || _preparing) return;
    setState(() => _preparing = true);
    try {
      final snapshot = await coordinator.prepare(
        resume: resume,
        onProgress: (value) {
          if (mounted) setState(() => _preparationSnapshot = value);
        },
      );
      if (mounted) setState(() => _preparationSnapshot = snapshot);
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _retryPreparation() async {
    final coordinator = widget.preparation;
    if (coordinator == null) return;
    await coordinator.retryRecoverable();
    await _loadPreparation();
    await _prepare(resume: true);
  }

  @override
  Widget build(BuildContext context) {
    final pending = _operations
        .where((item) => item.state == OfflineOperationState.pending)
        .length;
    final syncing = _operations
        .where((item) => item.state == OfflineOperationState.syncing)
        .length;
    final conflicts = _operations
        .where((item) => item.state == OfflineOperationState.conflict)
        .length;
    final review = _operations
        .where((item) => item.state == OfflineOperationState.requiresReview)
        .length;
    return Scaffold(
      appBar: AppBar(title: const Text('Sincronización y almacenamiento')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_connectivity?.canSync == true
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined),
                  title: Text(_connectivity == null
                      ? 'Comprobando disponibilidad…'
                      : _connectivityLabel(_connectivity!.status)),
                  subtitle: const Text(
                    'Se consulta Supabase directamente; una red Wi‑Fi por sí sola no confirma disponibilidad.',
                  ),
                  trailing: IconButton(
                    tooltip: 'Comprobar de nuevo',
                    onPressed: _checkRuntime,
                    icon: const Icon(Icons.refresh),
                  ),
                ),
                if (_storage case final storage?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.storage_outlined),
                    title: Text(storage.usedBytes == null
                        ? 'Almacenamiento: no medible'
                        : 'Almacenamiento local: ${_formatBytes(storage.usedBytes!)}'),
                    subtitle: Text(storage.description),
                  ),
                const Divider(),
                _count('Operaciones pendientes', pending, Icons.schedule),
                _count('Operaciones sincronizando', syncing, Icons.sync),
                _count('Conflictos', conflicts, Icons.warning_amber_outlined),
                _count(
                    'Requieren revisión', review, Icons.rate_review_outlined),
                if (_preparationSnapshot case final snapshot?) ...[
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(snapshot.prepared
                        ? Icons.check_circle_outline
                        : Icons.cloud_download_outlined),
                    title: Text(snapshot.prepared
                        ? 'Preparado para trabajar offline'
                        : 'Preparación offline incompleta'),
                    subtitle: Text(
                        '${snapshot.completedCount}/${snapshot.totalCount} entidades completas · ${(snapshot.progress * 100).toStringAsFixed(0)}%'),
                  ),
                  for (final task in snapshot.tasks)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 16),
                      title: Text(task.id),
                      trailing: Text(task.complete
                          ? '${task.count} · completo'
                          : task.status == 'error'
                              ? 'Error'
                              : task.status),
                      subtitle: task.error == null ? null : Text(task.error!),
                    ),
                  if (snapshot.lastSuccessfulAt != null)
                    Text('Última preparación: ${snapshot.lastSuccessfulAt}'),
                ],
                const SizedBox(height: 16),
                if (widget.preparation != null)
                  FilledButton.icon(
                    onPressed: _preparing
                        ? null
                        : () => _prepare(
                            resume: _preparationSnapshot?.prepared != true),
                    icon: _preparing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(_preparationSnapshot?.running == true
                            ? Icons.play_arrow
                            : Icons.download_for_offline_outlined),
                    label: Text(_preparationSnapshot?.running == true
                        ? 'Reanudar descarga'
                        : 'Preparar información offline'),
                  ),
                if (widget.preparation != null &&
                    _preparationSnapshot?.tasks
                            .any((task) => task.status == 'error') ==
                        true)
                  TextButton.icon(
                    onPressed: _preparing ? null : _retryPreparation,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar errores recuperables'),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _syncing ? null : _sync,
                  icon: _syncing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  label: const Text('Sincronizar ahora'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Las operaciones no confirmadas no se eliminan mediante una limpieza ordinaria. Los datos pendientes se mantienen separados de los datos confirmados.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'La sincronización automática funciona mientras la aplicación está abierta y vuelve a intentarse al regresar al primer plano. Si la aplicación está completamente cerrada, las operaciones permanecen en el outbox y se reanudan al abrirla; WorkManager no está habilitado.',
                ),
              ],
            ),
    );
  }

  Widget _count(String label, int value, IconData icon) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        trailing: Text(
          '$value',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );

  String _connectivityLabel(ServerConnectivityStatus status) =>
      switch (status) {
        ServerConnectivityStatus.checking => 'Comprobando disponibilidad…',
        ServerConnectivityStatus.available => 'Supabase disponible',
        ServerConnectivityStatus.sessionExpired =>
          'Servidor disponible; sesión expirada',
        ServerConnectivityStatus.timeout => 'Tiempo de espera agotado',
        ServerConnectivityStatus.dnsUnavailable => 'DNS no disponible',
        ServerConnectivityStatus.supabaseUnavailable =>
          'Supabase no disponible',
        ServerConnectivityStatus.recoverableError =>
          'Error recuperable de conexión',
        ServerConnectivityStatus.wifiWithoutInternet =>
          'Red local sin Internet',
        ServerConnectivityStatus.offline => 'Sin conexión',
      };

  String _formatBytes(int value) {
    if (value < 1024) return '$value B';
    if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} KB';
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
