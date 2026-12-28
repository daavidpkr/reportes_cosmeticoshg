import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la migración conserva el aislamiento y expone el contrato vencido', () {
    final sql = File(
            'supabase/migrations/20261228200000_customer_overdue_summary_fields.sql')
        .readAsStringSync();

    expect(sql, contains('list_enterprise_customer_summaries'));
    expect(sql, contains("'overdue_debt'"));
    expect(sql, contains("'overdue_invoice_count'"));
    expect(sql, contains("'pending_invoice_count'"));
    expect(sql, contains("public.require_current_organization_id()"));
    expect(sql, contains("f.operational_status = 'cancelled'"));
    expect(sql, contains("timezone('America/Guayaquil', now())::date"));
    expect(sql, contains('and pr.active'));
    expect(sql, contains("'partial_invoices'"));
    expect(sql, contains("'operational_status', operational_status"));
    expect(sql, isNot(contains('select pr.active, pr.payment_date')));
    expect(
        RegExp(r'where pr\.organization_id = f\.organization_id[\s\S]*?and pr\.active')
            .hasMatch(sql),
        isTrue);
    expect(
        RegExp(r'where pr\.organization_id = org[\s\S]*?and pr\.active')
            .hasMatch(sql),
        isTrue);
    expect(sql, contains('grant execute'));
    expect(sql, isNot(contains('drop function')));
    expect(sql, isNot(contains('drop table')));
  });
}
