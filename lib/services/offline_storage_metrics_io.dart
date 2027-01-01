import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'offline_storage_metrics.dart';

Future<OfflineStorageMetrics> measureOfflineStorageImpl() async {
  try {
    final root = await getApplicationSupportDirectory();
    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) total += await entity.length();
    }
    return OfflineStorageMetrics(
      kind: StorageMeasurementKind.exact,
      usedBytes: total,
      cacheBytes: total,
      pendingBytes: null,
      description: 'Tamaño real del almacenamiento local de la aplicación.',
    );
  } catch (_) {
    return const OfflineStorageMetrics(
      kind: StorageMeasurementKind.unavailable,
      usedBytes: null,
      cacheBytes: null,
      pendingBytes: null,
      description: 'No fue posible medir el almacenamiento local.',
    );
  }
}
