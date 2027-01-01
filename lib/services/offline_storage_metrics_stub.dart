import 'offline_storage_metrics.dart';

Future<OfflineStorageMetrics> measureOfflineStorageImpl() async =>
    const OfflineStorageMetrics(
      kind: StorageMeasurementKind.unavailable,
      usedBytes: null,
      cacheBytes: null,
      pendingBytes: null,
      description: 'Medición no disponible en esta plataforma.',
    );
