import 'package:flutter/material.dart';
import '../services/offline_store.dart';

class OfflineSyncCenterScreen extends StatefulWidget {
  const OfflineSyncCenterScreen({this.onSync, super.key});

  final Future<void> Function()? onSync;

  @override
  State<OfflineSyncCenterScreen> createState() =>
      _OfflineSyncCenterScreenState();
}

class _OfflineSyncCenterScreenState extends State<OfflineSyncCenterScreen> {
  List<OfflineOperation> _operations = const [];
  bool _loading = true;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load();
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
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.cloud_off_outlined),
                  title: Text('Conexión real no verificada'),
                  subtitle: Text(
                    'La conexión nominal del dispositivo no se considera confirmación de disponibilidad de Supabase.',
                  ),
                ),
                const Divider(),
                _count('Operaciones pendientes', pending, Icons.schedule),
                _count('Operaciones sincronizando', syncing, Icons.sync),
                _count('Conflictos', conflicts, Icons.warning_amber_outlined),
                _count(
                    'Requieren revisión', review, Icons.rate_review_outlined),
                const SizedBox(height: 16),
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
}
