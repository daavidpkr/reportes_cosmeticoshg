import 'offline_storage_metrics.dart';

Future<OfflineStorageMetrics> measureOfflineStorageImpl() async =>
    const OfflineStorageMetrics(
      kind: StorageMeasurementKind.estimated,
      usedBytes: null,
      cacheBytes: null,
      pendingBytes: null,
      description:
          'El navegador no expone una medición fiable del uso de IndexedDB en esta aplicación.',
    );
