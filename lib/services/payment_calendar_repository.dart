import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/payment_calendar_entry.dart';
import '../models/billing_customer.dart';
import 'request_id.dart';

abstract interface class PaymentCalendarDataSource {
  Future<List<PaymentCalendarEntry>> listMonth(DateTime month);
  Future<PaymentCalendarEntry> updateReminder({
    required PaymentCalendarEntry entry,
    required DateTime reminderDate,
    required String comment,
  });
}

abstract interface class CalendarPaymentDataSource {
  Future<double> recordPayment({
    required PaymentCalendarEntry entry,
    required double amount,
    String comment,
    int? receiptNumber,
    String paymentMethod,
    String? checkNumber,
    String? bankId,
    DateTime? checkDate,
    bool payInFull,
  });
}

abstract interface class CalendarPaymentDateDataSource {
  Future<void> persistLatestPaymentDate(
      PaymentCalendarEntry entry, DateTime paymentDate);
}

abstract interface class CalendarCustomerDataSource {
  Future<BillingCustomer?> resolveCustomer(String facturaId);
}

abstract interface class CalendarInvoiceSchedulingDataSource {
  Future<List<SchedulableInvoice>> searchSchedulableInvoices(String query);
  Future<PaymentCalendarEntry> scheduleInvoice({
    required String facturaId,
    required DateTime date,
    String comment = '',
  });
}

class PaymentCalendarRepository
    implements
        PaymentCalendarDataSource,
        CalendarPaymentDataSource,
        CalendarPaymentDateDataSource,
        CalendarCustomerDataSource,
        CalendarInvoiceSchedulingDataSource {
  PaymentCalendarRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  @override
  Future<BillingCustomer?> resolveCustomer(String facturaId) async {
    final row = await _client
        .from('invoice_payment_terms')
        .select(
            'customer_id,billing_customers(id,name,commercial_name,payment_term_days,horario_atencion,configuration_active)')
        .eq('factura_id', facturaId)
        .maybeSingle();
    final customer = row?['billing_customers'];
    return customer is Map
        ? BillingCustomer.fromJson(Map<String, dynamic>.from(customer))
        : null;
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> _ensureInvoiceMutable(String facturaId) async {
    final master = await _client
        .from('facturas_maestras')
        .select('operational_status')
        .eq('ref_fact', facturaId.trim())
        .maybeSingle();
    if (master?['operational_status']?.toString() == 'cancelled') {
      throw StateError('Factura anulada: las acciones están bloqueadas');
    }
  }

  @override
  Future<List<PaymentCalendarEntry>> listMonth(DateTime month) async {
    final rows = await _client.rpc('list_pending_payment_calendar', params: {
      'p_month': _date(DateTime(month.year, month.month)),
    });
    return (rows as List)
        .map(
            (row) => PaymentCalendarEntry.fromJson(row as Map<String, dynamic>))
        .where((entry) => entry.balance > .005)
        .toList();
  }

  @override
  Future<List<SchedulableInvoice>> searchSchedulableInvoices(
      String query) async {
    final rows = await _client.rpc('search_schedulable_invoices', params: {
      'p_search': query.trim(),
      'p_limit': 30,
    });
    return (rows as List)
        .map((row) => SchedulableInvoice.fromJson(row as Map<String, dynamic>))
        .where((entry) => entry.balance > .005)
        .toList(growable: false);
  }

  @override
  Future<PaymentCalendarEntry> scheduleInvoice({
    required String facturaId,
    required DateTime date,
    String comment = '',
  }) async {
    await _ensureInvoiceMutable(facturaId);
    final rows = await _client.rpc('schedule_invoice_on_calendar', params: {
      'p_request_id': newRequestId(),
      'p_factura_id': facturaId.trim(),
      'p_requested_payment_date': _date(date),
      'p_comment': comment.trim(),
    });
    return PaymentCalendarEntry.fromJson(
        (rows as List).single as Map<String, dynamic>);
  }

  @override
  Future<PaymentCalendarEntry> updateReminder({
    required PaymentCalendarEntry entry,
    required DateTime reminderDate,
    required String comment,
  }) async {
    await _ensureInvoiceMutable(entry.facturaId);
    final rows = await _client.rpc('update_payment_calendar_reminder', params: {
      'p_request_id': newRequestId(),
      'p_reminder_id': entry.reminderId,
      'p_requested_payment_date': _date(reminderDate),
      'p_comment': comment.trim(),
    });
    final row = (rows as List).single as Map<String, dynamic>;
    return entry.copyWith(
      reminderDate: DateTime.parse(row['effective_payment_date'].toString()),
      comment: row['comment']?.toString() ?? '',
    );
  }

  @override
  Future<double> recordPayment({
    required PaymentCalendarEntry entry,
    required double amount,
    String comment = '',
    int? receiptNumber,
    String paymentMethod = 'efectivo',
    String? checkNumber,
    String? bankId,
    DateTime? checkDate,
    bool payInFull = false,
  }) async {
    await _ensureInvoiceMutable(entry.facturaId);
    final requestId = newRequestId();
    try {
      final rows = await _client.rpc('record_calendar_payment', params: {
        'p_request_id': requestId,
        'p_reminder_id': entry.reminderId,
        'p_amount': amount,
        'p_comment': comment.trim(),
        'p_receipt_number': receiptNumber,
        'p_payment_method': paymentMethod,
        'p_check_number':
            paymentMethod == 'cheque' ? checkNumber?.trim() : null,
        'p_bank_id': paymentMethod == 'cheque' ? bankId?.trim() : null,
        'p_pay_in_full': payInFull,
      });
      final row = (rows as List).single as Map<String, dynamic>;
      final remaining = (row['remaining_balance'] as num).toDouble();
      await _confirmCanonicalPayment(entry, remaining,
          expectedAmount: payInFull ? entry.balance : amount,
          expectedComment: comment,
          expectedReceipt: receiptNumber,
          expectedMethod: paymentMethod,
          expectedCheckNumber:
              paymentMethod == 'cheque' ? checkNumber?.trim() : null,
          expectedBankId: paymentMethod == 'cheque' ? bankId?.trim() : null);
      if (paymentMethod == 'cheque' && checkDate != null) {
        await _persistLatestCheckDate(
          entry,
          checkDate,
          expectedAmount: payInFull ? entry.balance : amount,
        );
      }
      return remaining;
    } catch (error, stackTrace) {
      // RPC may have committed before PostgREST reported a null/transport
      // response. A canonical match is success; there is no retry here.
      final canonical = await _readCanonicalPayment(entry.facturaId);
      if (canonical != null &&
          _canonicalPaymentMatches(canonical,
              amount: payInFull ? entry.balance : amount,
              comment: comment,
              receipt: receiptNumber,
              method: paymentMethod,
              checkNumber:
                  paymentMethod == 'cheque' ? checkNumber?.trim() : null,
              bankId: paymentMethod == 'cheque' ? bankId?.trim() : null,
              expectedBalance:
                  (entry.balance - (payInFull ? entry.balance : amount))
                      .clamp(0, double.infinity)
                      .toDouble())) {
        return canonical.balance;
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> _persistLatestCheckDate(
    PaymentCalendarEntry entry,
    DateTime checkDate, {
    required double expectedAmount,
  }) async {
    final target = await _client
        .from('reportes_ventas')
        .select(
            'nro_fila,mes_reporte,abonos,metodos_pago_abonos,fechas_cheque_abonos')
        .eq('ref_fact', entry.facturaId)
        .order('mes_reporte', ascending: true)
        .order('nro_fila', ascending: true)
        .limit(1)
        .maybeSingle();
    final amounts = target?['abonos'] as List? ?? const [];
    if (target == null || amounts.isEmpty) {
      throw StateError('canonical payment row was not found');
    }
    final index = amounts.length - 1;
    final methods = target['metodos_pago_abonos'] as List? ?? const [];
    final dates =
        List<Object?>.from(target['fechas_cheque_abonos'] as List? ?? const []);
    while (dates.length < amounts.length) {
      dates.add(null);
    }
    dates[index] = _date(checkDate);
    await _client.rpc('enterprise_set_report_payment_check_date', params: {
      'p_request_id': newRequestId(),
      'p_ref_fact': entry.facturaId,
      'p_row_number': target['nro_fila'],
      'p_report_name': target['mes_reporte'].toString(),
      'p_payment_index': index,
      'p_expected_amount': expectedAmount,
      'p_expected_method': methods.length > index ? methods[index] : 'cheque',
      'p_check_date': _date(checkDate),
    });
  }

  @override
  Future<void> persistLatestPaymentDate(
      PaymentCalendarEntry entry, DateTime paymentDate) async {
    final target = await _client
        .from('reportes_ventas')
        .select('nro_fila,mes_reporte,abonos,fechas_abonos')
        .eq('ref_fact', entry.facturaId)
        .order('mes_reporte', ascending: true)
        .order('nro_fila', ascending: true)
        .limit(1)
        .maybeSingle();
    final amounts = target?['abonos'] as List? ?? const [];
    if (target == null || amounts.isEmpty) {
      throw StateError('canonical payment row was not found');
    }
    final dates = List<Object?>.from(
      target['fechas_abonos'] as List? ?? const [],
    );
    while (dates.length < amounts.length) {
      dates.add(null);
    }
    dates[amounts.length - 1] = paymentDate.toIso8601String().substring(0, 10);
    try {
      await _client.rpc('enterprise_set_report_payment_dates', params: {
        'p_request_id': newRequestId(),
        'p_report_name': target['mes_reporte'].toString(),
        'p_row_number': target['nro_fila'],
        'p_payment_dates': dates,
      });
    } catch (error, stackTrace) {
      final confirmed = await _client
          .from('reportes_ventas')
          .select('abonos,fechas_abonos')
          .eq('ref_fact', entry.facturaId)
          .eq('nro_fila', target['nro_fila'])
          .eq('mes_reporte', target['mes_reporte'])
          .single();
      final amounts = confirmed['abonos'] as List? ?? const [];
      final confirmedDates = confirmed['fechas_abonos'] as List? ?? const [];
      final lastDate = amounts.isEmpty || confirmedDates.length < amounts.length
          ? null
          : confirmedDates[amounts.length - 1]?.toString();
      if (lastDate == _date(paymentDate)) return;
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<_CanonicalPayment?> _readCanonicalPayment(String facturaId) async {
    final rows = await _client
        .from('reportes_ventas')
        .select(
            'abonos,numeros_recibo,comentarios_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos,fechas_cheque_abonos')
        .eq('ref_fact', facturaId.trim());
    final reportRows = List<Map<String, dynamic>>.from(rows);
    if (reportRows.isEmpty) return null;
    final invoice = await _client
        .from('facturas_maestras')
        .select('venta,operational_status')
        .eq('ref_fact', facturaId.trim())
        .single();
    final payments = reportRows.expand((row) {
      final amounts = row['abonos'] as List? ?? const [];
      final receipts = row['numeros_recibo'] as List? ?? const [];
      final comments = row['comentarios_abonos'] as List? ?? const [];
      final methods = row['metodos_pago_abonos'] as List? ?? const [];
      final checkNumbers = row['numeros_cheque_abonos'] as List? ?? const [];
      final bankIds = row['bancos_emisores_abonos'] as List? ?? const [];
      final checkDates = row['fechas_cheque_abonos'] as List? ?? const [];
      return List.generate(
          amounts.length,
          (index) => (
                amount: (amounts[index] as num).toDouble(),
                receipt: index < receipts.length && receipts[index] != null
                    ? int.tryParse(receipts[index].toString())
                    : null,
                comment: index < comments.length
                    ? comments[index]?.toString() ?? ''
                    : '',
                method: index < methods.length && methods[index] != null
                    ? methods[index].toString()
                    : 'efectivo',
                checkNumber:
                    index < checkNumbers.length && checkNumbers[index] != null
                        ? checkNumbers[index].toString()
                        : null,
                bankId: index < bankIds.length && bankIds[index] != null
                    ? bankIds[index].toString()
                    : null,
                checkDate:
                    index < checkDates.length && checkDates[index] != null
                        ? DateTime.tryParse(checkDates[index].toString())
                        : null,
              ));
    }).toList(growable: false);
    final paid = payments.fold<double>(0, (sum, item) => sum + item.amount);
    return _CanonicalPayment(
      balance: ((invoice['venta'] as num).toDouble() - paid)
          .clamp(0, double.infinity)
          .toDouble(),
      payments: payments,
    );
  }

  bool _canonicalPaymentMatches(_CanonicalPayment canonical,
      {required double amount,
      required String comment,
      required int? receipt,
      required String method,
      required String? checkNumber,
      required String? bankId,
      required double expectedBalance}) {
    return (canonical.balance - expectedBalance).abs() <= .005 &&
        canonical.payments.any((payment) =>
            (payment.amount - amount).abs() <= .005 &&
            payment.receipt == receipt &&
            payment.comment.trim() == comment.trim() &&
            payment.method == method &&
            payment.checkNumber == checkNumber &&
            payment.bankId == bankId);
  }

  Future<void> _confirmCanonicalPayment(
      PaymentCalendarEntry entry, double expectedBalance,
      {required double expectedAmount,
      required String expectedComment,
      required int? expectedReceipt,
      required String expectedMethod,
      required String? expectedCheckNumber,
      required String? expectedBankId}) async {
    final invoice = await _client
        .from('facturas_maestras')
        .select('ref_fact,nro_fact,venta,operational_status')
        .eq('ref_fact', entry.facturaId)
        .single();
    final rows = await _client
        .from('reportes_ventas')
        .select(
            'ref_fact,mes_reporte,vendedor,abonos,numeros_recibo,comentarios_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
        .eq('ref_fact', entry.facturaId);
    final reportRows = List<Map<String, dynamic>>.from(rows);
    if (invoice['ref_fact']?.toString() != entry.facturaId ||
        reportRows.isEmpty) {
      throw StateError('canonical invoice row was not confirmed');
    }
    if (invoice['operational_status']?.toString() == 'cancelled') {
      throw StateError('Factura anulada: las acciones están bloqueadas');
    }
    final paid = reportRows
        .expand((row) => row['abonos'] as List? ?? const [])
        .fold<double>(0, (sum, value) => sum + (value as num).toDouble());
    final sale = (invoice['venta'] as num).toDouble();
    final canonicalBalance = (sale - paid).clamp(0, double.infinity);
    if ((canonicalBalance - expectedBalance).abs() > .005) {
      throw StateError('canonical payment balance was not confirmed');
    }
    final amounts =
        reportRows.expand((row) => row['abonos'] as List? ?? const []);
    final comments = reportRows
        .expand((row) => row['comentarios_abonos'] as List? ?? const []);
    final receipts =
        reportRows.expand((row) => row['numeros_recibo'] as List? ?? const []);
    final methods = reportRows
        .expand((row) => row['metodos_pago_abonos'] as List? ?? const []);
    final checkNumbers = reportRows
        .expand((row) => row['numeros_cheque_abonos'] as List? ?? const []);
    final bankIds = reportRows
        .expand((row) => row['bancos_emisores_abonos'] as List? ?? const []);
    if (!List.generate(amounts.length, (index) => index).any((index) =>
        ((amounts.elementAt(index) as num).toDouble() - expectedAmount).abs() <=
            .005 &&
        (index >= receipts.length || receipts.elementAt(index) == null
                ? null
                : int.tryParse(receipts.elementAt(index).toString())) ==
            expectedReceipt &&
        (index >= comments.length
                    ? ''
                    : comments.elementAt(index)?.toString() ?? '')
                .trim() ==
            expectedComment.trim() &&
        (index >= methods.length
                ? 'efectivo'
                : methods.elementAt(index)?.toString() ?? 'efectivo') ==
            expectedMethod &&
        (index >= checkNumbers.length
                ? null
                : checkNumbers.elementAt(index)?.toString()) ==
            expectedCheckNumber &&
        (index >= bankIds.length ? null : bankIds.elementAt(index)?.toString()) ==
            expectedBankId)) {
      throw StateError('canonical payment data was not confirmed');
    }
  }
}

typedef _CanonicalPaymentItem = ({
  double amount,
  int? receipt,
  String comment,
  String method,
  String? checkNumber,
  String? bankId,
  DateTime? checkDate,
});

class _CanonicalPayment {
  const _CanonicalPayment({required this.balance, required this.payments});

  final double balance;
  final List<_CanonicalPaymentItem> payments;
}
