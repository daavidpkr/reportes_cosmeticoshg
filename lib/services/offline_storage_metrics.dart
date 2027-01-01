import 'offline_storage_metrics_stub.dart'
    if (dart.library.io) 'offline_storage_metrics_io.dart'
    if (dart.library.js_interop) 'offline_storage_metrics_web.dart';

enum StorageMeasurementKind { exact, estimated, unavailable }

class OfflineStorageMetrics {
  const OfflineStorageMetrics({
    required this.kind,
    required this.usedBytes,
    required this.cacheBytes,
    required this.pendingBytes,
    required this.description,
  });

  final StorageMeasurementKind kind;
  final int? usedBytes;
  final int? cacheBytes;
  final int? pendingBytes;
  final String description;
}

Future<OfflineStorageMetrics> measureOfflineStorage() =>
    measureOfflineStorageImpl();
