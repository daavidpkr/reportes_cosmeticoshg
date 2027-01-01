import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

import '../models/customer_history.dart';
import '../models/billing_customer.dart';
import 'request_id.dart';
import 'offline_confirmed_cache.dart';

abstract interface class CustomerHistoryDataSource {
  Future<CustomerHistoryPage> load({
    required String customerId,
    required int offset,
    String status,
    String search,
    String sort,
  });
  Future<InvoiceTermRecalculation> previewRecalculation(String reference);
  Future<InvoiceTermRecalculation> reprogramInvoice(
      InvoiceTermRecalculation preview);
}

abstract interface class CustomerContactDataSource {
  Future<Map<String, dynamic>> updateContact({
    required String customerId,
    required String address,
    required String phone,
    required String email,
  });

  Future<BillingCustomer> restoreField(String customerId, String field);
}

class CustomerHistoryRepository
    implements CustomerHistoryDataSource, CustomerContactDataSource {
  CustomerHistoryRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  @override
  Future<CustomerHistoryPage> load({
    required String customerId,
    required int offset,
    String status = 'all',
    String search = '',
    String sort = 'recent',
  }) async {
    const rpc = 'list_customer_invoice_history';
    try {
      final results = await Future.wait([
        _client.rpc(rpc, params: {
          'p_customer_id': customerId,
          'p_offset': offset,
          'p_limit': 25,
          'p_status': status,
          'p_search': search.trim(),
          'p_sort': sort,
        }),
        _client
            .rpc('get_customer_profile', params: {'p_customer_id': customerId}),
      ]);
      try {
        final payload = Map<String, dynamic>.from(results[0] as Map);
        payload['customer'] = results[1];
        final page = CustomerHistoryPage.fromJson(payload);
        final scope = await _cacheScope();
        if (scope != null) {
          await OfflineConfirmedCache.instance.replace(
            entity: _historyEntity(customerId, offset, status, search, sort),
            scope: scope,
            items: [payload],
            complete: true,
          );
        }
        return page;
      } catch (error) {
        debugPrint(
            'CustomerHistoryError type=${error.runtimeType} rpc=$rpc stage=serialization');
        rethrow;
      }
    } on PostgrestException catch (error) {
      final cached = await _readCachedPage(
          customerId: customerId,
          offset: offset,
          status: status,
          search: search,
          sort: sort);
      if (cached != null) return cached;
      debugPrint(
          'CustomerHistoryError type=PostgrestException rpc=$rpc code=${error.code} stage=rpc message=${_safeMessage(error.message)}');
      rethrow;
    } catch (error, stackTrace) {
      final cached = await _readCachedPage(
          customerId: customerId,
          offset: offset,
          status: status,
          search: search,
          sort: sort);
      if (cached != null) return cached;
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  String _historyEntity(String customerId, int offset, String status,
          String search, String sort) =>
      'customer_history:${Uri.encodeComponent(customerId)}:$offset:${Uri.encodeComponent(status)}:${Uri.encodeComponent(search.trim())}:${Uri.encodeComponent(sort)}';

  Future<CustomerHistoryPage?> _readCachedPage({
    required String customerId,
    required int offset,
    required String status,
    required String search,
    required String sort,
  }) async {
    final scope = await _cacheScope();
    if (scope == null) return null;
    final cached = await OfflineConfirmedCache.instance.read(
      entity: _historyEntity(customerId, offset, status, search, sort),
      scope: scope,
    );
    if (cached?.complete != true || cached!.items.isEmpty) return null;
    return CustomerHistoryPage.fromJson(cached.items.first);
  }

  Future<OfflineCacheScope?> _cacheScope() async {
    final user = _safeCurrentUser();
    if (user == null) return null;
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    var organizationId = metadata['organization_id']?.toString();
    if (organizationId == null || organizationId.isEmpty) {
      try {
        organizationId =
            (await _client.rpc('current_organization_id'))?.toString();
      } catch (_) {
        return null;
      }
    }
    final projectId = Uri.tryParse(_client.rest.url)?.host ?? '';
    final scope = OfflineCacheScope(
      projectId: projectId,
      userId: user.id,
      organizationId: organizationId ?? '',
    );
    return scope.isValid ? scope : null;
  }

  User? _safeCurrentUser() {
    try {
      return _client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<InvoiceTermRecalculation> previewRecalculation(
      String reference) async {
    final result = await _client.rpc('preview_invoice_term_recalculation',
        params: {'p_ref_fact': reference});
    final json = Map<String, dynamic>.from(result as Map);
    if (json['status'] == 'not_found' || json['status'] == 'not_eligible') {
      throw InvoiceReprogramException(json['reason']?.toString() ?? 'conflict');
    }
    return InvoiceTermRecalculation.fromJson(json);
  }

  @override
  Future<InvoiceTermRecalculation> reprogramInvoice(
      InvoiceTermRecalculation preview) async {
    final result =
        await _client.rpc('reprogram_invoice_with_current_term', params: {
      'p_request_id': newRequestId(),
      'p_ref_fact': preview.reference,
      'p_expected_term_days': preview.termDays,
      'p_expected_invoice_date':
          preview.invoiceDate.toIso8601String().split('T').first,
      'p_expected_current_date':
          preview.currentDate?.toIso8601String().split('T').first,
      'p_expected_reminder_updated_at':
          preview.reminderUpdatedAt?.toUtc().toIso8601String(),
    });
    return InvoiceTermRecalculation.fromJson(
        Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<Map<String, dynamic>> updateContact({
    required String customerId,
    required String address,
    required String phone,
    required String email,
  }) async =>
      Map<String, dynamic>.from(await _client.rpc(
        'update_customer_contact',
        params: {
          'p_customer_id': customerId,
          'p_address': address,
          'p_phone': phone,
          'p_email': email,
        },
      ) as Map);

  @override
  Future<BillingCustomer> restoreField(String customerId, String field) async =>
      BillingCustomer.fromJson(Map<String, dynamic>.from(await _client.rpc(
        'restore_customer_field',
        params: {'p_customer_id': customerId, 'p_field': field},
      ) as Map));

  String _safeMessage(String message) => message
      .replaceAll(RegExp(r'[\r\n]+'), ' ')
      .substring(0, message.length > 160 ? 160 : message.length);
}
