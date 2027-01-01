import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/services/offline_confirmed_cache.dart';
import 'package:cosmeticos_hg_reportes/services/offline_database.dart';
import 'package:cosmeticos_hg_reportes/services/offline_preparation_coordinator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => Directory.systemTemp.path,
  );

  const scope = OfflineCacheScope(
    projectId: 'preparation-project',
    userId: 'preparation-user',
    organizationId: 'preparation-org',
  );

  setUp(() async {
    await OfflineLocalDatabase.instance
        .delete('offline-preparation:${scope.fingerprint}');
  });

  test('reanuda después de interrupción sin repetir tareas completas',
      () async {
    var firstRuns = 0;
    var secondRuns = 0;
    var failSecond = true;
    OfflinePreparationCoordinator create() => OfflinePreparationCoordinator(
          scope: scope,
          tasks: [
            OfflinePreparationTask(id: 'reports', run: () async => ++firstRuns),
            OfflinePreparationTask(
                id: 'customers',
                run: () async {
                  secondRuns++;
                  if (failSecond) throw StateError('interrupción');
                  return 4;
                }),
          ],
        );

    final interrupted = await create().prepare();
    expect(interrupted.tasks[0].complete, isTrue);
    expect(interrupted.tasks[1].status, 'error');
    expect(firstRuns, 1);
    expect(secondRuns, 1);

    failSecond = false;
    final resumed = await create().prepare();
    expect(resumed.prepared, isTrue);
    expect(firstRuns, 1);
    expect(secondRuns, 2);
  });
}
