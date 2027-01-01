import 'package:supabase_flutter/supabase_flutter.dart';

import 'catalog_repository.dart';
import 'customer_history_repository.dart';
import 'customer_terms_repository.dart';
import 'offline_confirmed_cache.dart';
import 'offline_preparation_coordinator.dart';
import 'payment_calendar_repository.dart';
import 'supabase_reportes_service.dart';
import 'vendedores_store.dart';

/// Production adapter set for the single offline preparation action. Every
/// task calls an existing repository/RPC and writes only confirmed projections.
class OfflineProductionPreparation {
  OfflineProductionPreparation({
    required this.client,
    required this.scope,
  });

  final SupabaseClient client;
  final OfflineCacheScope scope;

  OfflinePreparationCoordinator createCoordinator() =>
      OfflinePreparationCoordinator(scope: scope, tasks: [
        OfflinePreparationTask(id: 'reports_and_invoices', run: _reports),
        OfflinePreparationTask(id: 'customers_and_histories', run: _customers),
        OfflinePreparationTask(id: 'sellers', run: _sellers),
        OfflinePreparationTask(id: 'payment_calendar', run: _calendar),
        OfflinePreparationTask(id: 'catalogs', run: _catalogs),
      ]);

  Future<int> _reports() async {
    final service = SupabaseReportesService(client: client);
    final reports = await service.obtenerReportesMensuales();
    await OfflineConfirmedCache.instance.replace(
      entity: 'monthly_reports',
      scope: scope,
      items: reports,
      complete: true,
    );
    final global = <String, Map<String, dynamic>>{};
    var count = reports.length;
    for (final report in reports) {
      final year = (report['anio'] as num?)?.toInt();
      final month = (report['mes'] as num?)?.toInt();
      if (year == null || month == null) continue;
      final id = '$year-${month.toString().padLeft(2, '0')}';
      final rows = await service.obtenerFilasReporte(id);
      await OfflineConfirmedCache.instance.replace(
        entity: 'report_rows:$id',
        scope: scope,
        items: rows,
        complete: true,
      );
      for (final raw in rows) {
        final normalized = globalInvoiceRowToJson(
          globalInvoiceRowFromJson({...raw, 'mes_reporte': id}),
        );
        global['$id\u0000${normalized['nro_fila']}\u0000${normalized['ref_fact']}'] =
            normalized;
      }
      count += rows.length;
    }
    await OfflineConfirmedCache.instance.replace(
      entity: 'global_invoice_rows',
      scope: scope,
      items: global.values,
      complete: true,
    );
    return count;
  }

  Future<int> _customers() async {
    final customers =
        await CustomerTermsRepository(client: client).listCustomers();
    var count = customers.length;
    final history = CustomerHistoryRepository(client: client);
    for (final customer in customers) {
      if (customer.id.trim().isEmpty) continue;
      var offset = 0;
      while (true) {
        final page =
            await history.load(customerId: customer.id, offset: offset);
        count += page.invoices.length;
        if (page.invoices.isEmpty ||
            offset + page.invoices.length >= page.filteredCount) {
          break;
        }
        offset += page.invoices.length;
      }
    }
    return count;
  }

  Future<int> _sellers() async {
    final store = VendedoresStore(client: client);
    await store.cargar();
    return store.vendedores.length;
  }

  Future<int> _calendar() async {
    final repository = PaymentCalendarRepository(client: client);
    final available = await repository.listAvailablePaymentMonths();
    var count =
        available.values.fold<int>(0, (sum, months) => sum + months.length);
    for (final entry in available.entries) {
      for (final month in entry.value) {
        count +=
            (await repository.listMonth(DateTime(entry.key, month))).length;
      }
    }
    return count;
  }

  Future<int> _catalogs() async {
    final repository = SupabaseCatalogRepository(client: client);
    var offset = 0;
    var count = 0;
    while (true) {
      final page = await repository.list(offset: offset, limit: 100);
      count += page.length;
      if (page.length < 100) break;
      offset += page.length;
    }
    return count;
  }
}
