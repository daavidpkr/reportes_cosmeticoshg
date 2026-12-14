import '../../models/billing_customer.dart';
import '../../services/customer_terms_repository.dart';

abstract interface class ReportCustomerLookup {
  Future<BillingCustomer?> findById(String customerId);
}

class CustomerTermsLookupAdapter implements ReportCustomerLookup {
  CustomerTermsLookupAdapter(this.repository);

  final CustomerTermsRepository repository;

  @override
  Future<BillingCustomer?> findById(String customerId) =>
      repository.findCustomerById(customerId);
}

class ReportCustomerController {
  ReportCustomerController({
    required this.lookup,
    required this.repository,
    this.onChanged,
  });

  final ReportCustomerLookup lookup;
  final CustomerTermsDataSource repository;
  final Future<void> Function()? onChanged;

  Future<BillingCustomer?> resolve(String customerId) async {
    if (customerId.trim().isEmpty) return null;
    try {
      return await lookup.findById(customerId.trim());
    } catch (_) {
      return null;
    }
  }

  Future<int?> saveTerm(
    BillingCustomer customer,
    int days, {
    required bool applyExisting,
  }) async {
    if (days < 0) return null;
    try {
      await repository.savePaymentTerm(
        customer.id,
        days,
        applyExisting: applyExisting,
      );
      await onChanged?.call();
      return days;
    } catch (_) {
      return null;
    }
  }

  Future<BillingCustomer?> saveHours(
    BillingCustomer customer,
    String? hours,
  ) async {
    try {
      final updated = await repository.saveBusinessHours(customer.id, hours);
      await onChanged?.call();
      return updated;
    } catch (_) {
      return null;
    }
  }

  Future<CustomerSchedulingResult?> schedulePending(
    BillingCustomer customer,
  ) async {
    try {
      final result = await repository.schedulePending(customer);
      await onChanged?.call();
      return result;
    } catch (_) {
      return null;
    }
  }

  Future<bool> delete(BillingCustomer customer) async {
    try {
      await repository.deleteCustomer(customer);
      await onChanged?.call();
      return true;
    } catch (_) {
      return false;
    }
  }
}
