import 'package:cosmeticos_hg_reportes/screens/reporte/report_filter_engine.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_filters_controller.dart';
import 'package:cosmeticos_hg_reportes/services/report_filter_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ReportFilterPreferencesStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ReportFilterPreferencesStore();
  });

  test('restaura criterios válidos aislados por usuario y organización',
      () async {
    final saved = ReportFiltersController(preferences: store);
    await saved.restore(
      userId: 'user-a',
      organizationId: 'org-a',
      validSellers: const ['008'],
    );
    saved.setQuery('cliente');
    saved.setSeller('008');
    saved.setStatus('pendientes');
    saved.setPaymentTerm('30');
    saved.setColumnFilter('cliente', 'acme');
    saved.setSort('saldo', false);
    await saved.save();

    final restored = ReportFiltersController(preferences: store);
    await restored.restore(
      userId: 'user-a',
      organizationId: 'org-a',
      validSellers: const ['008'],
    );

    expect(restored.query, 'cliente');
    expect(restored.seller, '008');
    expect(restored.status, 'pendientes');
    expect(restored.paymentTerm, '30');
    expect(restored.columnFilters, {'cliente': 'acme'});
    expect(restored.sortColumn, 'saldo');
    expect(restored.sortAscending, isFalse);
    expect(restored.criteria, isA<ReportFilterCriteria>());
    expect(restored.criteria.query, 'cliente');

    final isolated = ReportFiltersController(preferences: store);
    await isolated.restore(
      userId: 'user-b',
      organizationId: 'org-a',
      validSellers: const ['008'],
    );
    expect(isolated.query, isEmpty);

    saved.dispose();
    restored.dispose();
    isolated.dispose();
  });

  test('descarta vendedor inválido al restaurar y persiste la corrección',
      () async {
    const preferences = ReportFilterPreferences(
      seller: 'Desconocido',
      query: 'texto',
      status: 'todos',
      paymentTerm: '',
    );
    await store.save(
      userId: 'user-a',
      organizationId: 'org-a',
      value: preferences,
    );

    final controller = ReportFiltersController(preferences: store);
    await controller.restore(
      userId: 'user-a',
      organizationId: 'org-a',
      validSellers: const ['Ana'],
    );

    expect(controller.query, 'texto');
    expect(controller.seller, isEmpty);
    final persisted = await store.load(
      userId: 'user-a',
      organizationId: 'org-a',
    );
    expect(persisted?.seller, isEmpty);
    controller.dispose();
  });

  test('modifica y limpia criterios y persistencia', () async {
    final controller = ReportFiltersController(preferences: store);
    await controller.restore(
      userId: 'user-a',
      organizationId: 'org-a',
      validSellers: const [],
    );
    controller.setQuery('abc');
    controller.setSeller('ANULADA');
    controller.setColumnFilter('cliente', 'acme');
    await controller.save();

    await controller.clear();

    expect(controller.query, isEmpty);
    expect(controller.seller, isEmpty);
    expect(controller.status, 'todos');
    expect(controller.columnFilters, isEmpty);
    expect(
      await store.load(userId: 'user-a', organizationId: 'org-a'),
      isNull,
    );
    controller.dispose();
  });
}
