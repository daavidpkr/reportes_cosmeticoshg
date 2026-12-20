import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/models/billing_customer.dart';
import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_customer_controller.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_payments_controller.dart';
import 'package:cosmeticos_hg_reportes/services/customer_terms_repository.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';

FilaVenta invoice({
  double sale = 100,
  String seller = 'Vendedor',
  String operationalStatus = 'normal',
  List<Abono>? payments,
}) =>
    FilaVenta(
      numero: 1,
      referencia: '001',
      numeroFactura: '001',
      cliente: 'Cliente',
      vendedor: seller,
      venta: sale,
      operationalStatus: operationalStatus,
      abonos: payments,
    );

class FakePaymentsService implements ReportPaymentsService {
  bool fail = false;
  String? deleteError;
  FilaVenta? conflictSnapshot;
  bool conflictOnce = false;
  Completer<FilaVenta>? blocker;
  int saves = 0;
  int deletes = 0;

  @override
  Future<FilaVenta> deletePayment(
    FilaVenta row,
    String reportName,
    int index,
    Abono expected,
  ) async {
    deletes++;
    if (conflictOnce) {
      conflictOnce = false;
      throw ReportPaymentConflictException(snapshot: conflictSnapshot!);
    }
    if (deleteError != null) throw StateError(deleteError!);
    if (fail) throw StateError('delete failed');
    return FilaVenta.fromJson(row.toJson())..abonos.removeAt(index);
  }

  @override
  Future<FilaVenta> savePayment(FilaVenta row, String reportName) async {
    saves++;
    if (conflictOnce) {
      conflictOnce = false;
      throw ReportPaymentConflictException(snapshot: conflictSnapshot!);
    }
    if (fail) throw StateError('save failed');
    if (blocker != null) return blocker!.future;
    return FilaVenta.fromJson(row.toJson());
  }
}

class FakeCustomerLookup implements ReportCustomerLookup {
  BillingCustomer? customer;
  @override
  Future<BillingCustomer?> findById(String customerId) async => customer;
}

class FakeCustomerRepository implements CustomerTermsDataSource {
  bool fail = false;
  int termsSaved = 0;
  int contactsSaved = 0;
  int scheduled = 0;
  int deleted = 0;

  void check() {
    if (fail) throw StateError('customer persistence failed');
  }

  @override
  Future<void> deleteCustomer(BillingCustomer customer) async {
    check();
    deleted++;
  }

  @override
  Future<InvoicePaymentPlan?> getInvoicePlan(String facturaId) async => null;

  @override
  Future<List<BillingCustomer>> listCustomers() async => const [];

  @override
  Future<int> previewImpact(String customerId, int days) async => 1;

  @override
  Future<int> savePaymentTerm(String customerId, int days,
      {required bool applyExisting}) async {
    check();
    termsSaved++;
    return 1;
  }

  @override
  Future<BillingCustomer> saveBusinessHours(
      String customerId, String? businessHours) async {
    check();
    contactsSaved++;
    return BillingCustomer(
      id: customerId,
      name: 'Cliente',
      commercialName: 'Comercial',
      paymentTermDays: 30,
      businessHours: businessHours,
    );
  }

  @override
  Future<CustomerSchedulingResult> schedulePending(
      BillingCustomer customer) async {
    check();
    scheduled++;
    return const CustomerSchedulingResult(
      eligibleCount: 2,
      createdCount: 1,
      skippedExistingCount: 1,
      skippedCount: 0,
    );
  }

  @override
  Future<DateTime?> saveInvoiceException(String facturaId, int? days,
          {required bool confirmManualOverride}) async =>
      null;
}

void main() {
  group('ReportPaymentsController', () {
    late FakePaymentsService service;
    late FilaVenta row;
    late ReportPaymentsController controller;
    var notifications = 0;

    setUp(() {
      service = FakePaymentsService();
      row = invoice();
      notifications = 0;
      controller = ReportPaymentsController(
        service: service,
        onPersisted: () async => notifications++,
      );
    });

    test('adds, edits, deletes and pays a complete invoice', () async {
      var result = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 20),
      );
      expect(result.succeeded, isTrue);
      expect(row.totalAbonos, 20);
      result = await controller.save(
        row: row,
        reportName: 'Enero 2026',
        index: 2,
        payment: Abono(valor: 100),
      );
      expect(result.succeeded, isTrue);
      expect(row.totalAbonos, 100);
      result = await controller.delete(
        row: row,
        reportName: 'Enero 2026',
        index: 2,
      );
      expect(result.succeeded, isTrue);
      expect(row.totalAbonos, 0);
      result = await controller.payInFull(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 100),
      );
      expect(result.succeeded, isTrue);
      expect(notifications, 4);
    });

    test('rejects overpayments and cancelled invoices without writing',
        () async {
      var result = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 101),
      );
      expect(result.status, ReportPaymentStatus.rejected);
      expect(service.saves, 0);
      row = invoice(operationalStatus: 'cancelled');
      result = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 1),
      );
      expect(result.status, ReportPaymentStatus.rejected);
      expect(service.saves, 0);
    });

    test('offers the receipt only on the positive-to-zero transition',
        () async {
      var result = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 25),
      );
      expect(result.shouldOfferReceipt, isFalse);
      result = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 75, fecha: DateTime(2026, 12, 20)),
      );
      expect(result.shouldOfferReceipt, isTrue);
      expect(result.completedInvoice, isNotNull);
      expect(result.completedInvoice!.totalAbonos, 100);
    });

    test('does not offer for pending verification, cancelled, or failed saves',
        () async {
      var pending = invoice(operationalStatus: 'pending_verification');
      var result = await controller.addPayment(
        row: pending,
        reportName: 'Enero 2026',
        payment: Abono(valor: 100),
      );
      expect(result.shouldOfferReceipt, isFalse);

      var cancelled = invoice(operationalStatus: 'cancelled');
      result = await controller.addPayment(
        row: cancelled,
        reportName: 'Enero 2026',
        payment: Abono(valor: 100),
      );
      expect(result.shouldOfferReceipt, isFalse);

      service.fail = true;
      result = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 100),
      );
      expect(result.status, ReportPaymentStatus.failed);
      expect(result.shouldOfferReceipt, isFalse);
    });

    test('blocks concurrent writes per invoice and rolls back on error',
        () async {
      final completer = Completer<FilaVenta>();
      service.blocker = completer;
      final first = controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 10),
      );
      final second = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 10),
      );
      expect(second.status, ReportPaymentStatus.busy);
      completer.complete(FilaVenta.fromJson(row.toJson()));
      expect((await first).succeeded, isTrue);

      service.blocker = null;
      service.fail = true;
      final before = row.totalAbonos;
      final failed = await controller.addPayment(
        row: row,
        reportName: 'Enero 2026',
        payment: Abono(valor: 5),
      );
      expect(failed.status, ReportPaymentStatus.failed);
      expect(row.totalAbonos, before);
    });

    test('classifies a remote payment conflict without mutating the row',
        () async {
      row = invoice(payments: [Abono(valor: 25)]);
      service.deleteError = 'payment_conflict reload_and_confirm';
      final result = await controller.delete(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
      );
      expect(result.status, ReportPaymentStatus.conflict);
      expect(row.totalAbonos, 25);
      expect(service.deletes, 1);
    });

    test('does not retry after a network error and keeps the payment',
        () async {
      row = invoice(payments: [Abono(valor: 12.50)]);
      service.deleteError = 'SocketException: network unavailable';

      final result = await controller.delete(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
      );

      expect(result.status, ReportPaymentStatus.network);
      expect(service.deletes, 1);
      expect(row.totalAbonos, 12.50);
    });

    test('classifies an expired session without retrying', () async {
      row = invoice(payments: [Abono(valor: 12.50)]);
      service.deleteError = 'JWT expired: 401 unauthorized';

      final result = await controller.delete(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
      );

      expect(result.status, ReportPaymentStatus.session);
      expect(service.deletes, 1);
    });

    test('handles the canonical 000000895 amount and leaves other payments',
        () async {
      row = FilaVenta(
        numero: 895,
        referencia: '000000895',
        numeroFactura: '000000895',
        venta: 29.25,
        abonos: [
          Abono(valor: 12.50, fecha: DateTime(2026, 12, 20)),
          Abono(valor: 4.25, comentario: 'Otro abono'),
        ],
      );

      final result = await controller.delete(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
      );

      expect(result.succeeded, isTrue);
      expect(row.abonos.single.valor, 4.25);
      expect(service.deletes, 1);
    });

    test('keeps delete success when a post-delete refresh throws', () async {
      row = invoice(payments: [Abono(valor: 12.50)]);
      controller = ReportPaymentsController(
        service: service,
        onPersisted: () async => throw StateError('refresh failed'),
      );

      final result = await controller.delete(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
      );

      expect(result.succeeded, isTrue);
      expect(row.totalAbonos, 0);
      expect(service.deletes, 1);
    });

    test('keeps save success when the post-save refresh throws', () async {
      row = invoice(payments: [Abono(valor: 12.50)]);
      controller = ReportPaymentsController(
        service: service,
        onPersisted: () async => throw StateError('refresh failed'),
      );

      final result = await controller.save(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
        payment: Abono(valor: 12.50),
      );

      expect(result.succeeded, isTrue);
      expect(row.totalAbonos, 12.50);
      expect(service.saves, 1);
    });

    test('refreshes the captured row after conflict and succeeds on retry',
        () async {
      row = invoice(payments: [
        Abono(valor: 12.50, fecha: DateTime(2026, 12, 20)),
      ]);
      service.conflictOnce = true;
      service.conflictSnapshot = invoice(payments: [
        Abono(valor: 12.50, fecha: DateTime(2026, 12, 20)),
      ]);

      final first = await controller.delete(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
      );
      expect(first.status, ReportPaymentStatus.conflict);
      expect(row.abonos.first.fecha, DateTime(2026, 12, 20));

      final second = await controller.delete(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
      );
      expect(second.succeeded, isTrue);
      expect(row.totalAbonos, 0);
      expect(service.deletes, 2);
    });

    test('refreshes the captured row before retrying an edit', () async {
      row = invoice(payments: [
        Abono(valor: 12.50, fecha: DateTime(2026, 12, 20)),
      ]);
      service.conflictOnce = true;
      service.conflictSnapshot = invoice(payments: [
        Abono(valor: 12.50, fecha: DateTime(2026, 12, 20)),
      ]);

      final first = await controller.save(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
        payment: Abono(valor: 10, fecha: DateTime(2026, 12, 21)),
      );
      expect(first.status, ReportPaymentStatus.conflict);
      expect(row.abonos.first.fecha, DateTime(2026, 12, 20));

      final second = await controller.save(
        row: row,
        reportName: 'Diciembre 2026',
        index: 0,
        payment: Abono(valor: 10, fecha: DateTime(2026, 12, 21)),
      );
      expect(second.succeeded, isTrue);
      expect(row.abonos.first.valor, 10);
      expect(row.abonos.first.fecha, DateTime(2026, 12, 21));
    });
  });

  group('ReportCustomerController', () {
    late FakeCustomerLookup lookup;
    late FakeCustomerRepository repository;
    late ReportCustomerController controller;
    const customer = BillingCustomer(
      id: 'customer-1',
      name: 'Cliente',
      commercialName: 'Comercial',
      paymentTermDays: 30,
    );

    setUp(() {
      lookup = FakeCustomerLookup()..customer = customer;
      repository = FakeCustomerRepository();
      controller = ReportCustomerController(
        lookup: lookup,
        repository: repository,
      );
    });

    test('resolves canonical customer and updates term/contact/schedule',
        () async {
      expect((await controller.resolve(' customer-1 '))?.id, 'customer-1');
      expect(await controller.saveTerm(customer, 45, applyExisting: true), 45);
      expect(
          (await controller.saveHours(customer, '09:00-17:00'))?.businessHours,
          '09:00-17:00');
      expect((await controller.schedulePending(customer))?.createdCount, 1);
      expect(repository.termsSaved, 1);
      expect(repository.contactsSaved, 1);
      expect(repository.scheduled, 1);
    });

    test('deletes safely and returns failure without local state changes',
        () async {
      expect(await controller.delete(customer), isTrue);
      repository.fail = true;
      expect(
          await controller.saveTerm(customer, 60, applyExisting: true), isNull);
      expect(await controller.delete(customer), isFalse);
      expect(repository.termsSaved, 0);
      expect(repository.deleted, 1);
    });
  });
}
