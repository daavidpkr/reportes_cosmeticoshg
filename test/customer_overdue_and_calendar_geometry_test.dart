import 'package:cosmeticos_hg_reportes/models/billing_customer.dart';
import 'package:cosmeticos_hg_reportes/models/payment_calendar_entry.dart';
import 'package:cosmeticos_hg_reportes/screens/payment_calendar/widgets/calendar_day_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lee el resumen vencido opcional sin alterar el saldo general', () {
    final customer = BillingCustomer.fromJson({
      'id': 'c-1',
      'name': 'Cliente',
      'commercial_name': 'Comercial',
      'payment_term_days': 30,
      'invoice_count': 4,
      'debt': 250,
      'overdue_debt': 125,
      'overdue_invoice_count': 2,
      'overdue': true,
    });

    expect(customer.debt, 250);
    expect(customer.overdueDebt, 125);
    expect(customer.overdueInvoiceCount, 2);

    final legacy = BillingCustomer.fromJson({
      'id': 'legacy',
      'name': 'Cliente legado',
      'commercial_name': '',
      'payment_term_days': 30,
      'debt': 100,
    });
    expect(legacy.overdueDebt, isNull);
    expect(legacy.overdueInvoiceCount, isNull);
  });

  test('acepta números JSON y cadenas numéricas sin confundir cero con null',
      () {
    final customer = BillingCustomer.fromJson({
      'id': 'c-string',
      'name': 'Cliente',
      'commercial_name': 'Comercial',
      'payment_term_days': '30',
      'invoice_count': '4',
      'debt': '250.00',
      'overdue_debt': '125.50',
      'overdue_invoice_count': '2',
      'pending_invoice_count': '3',
    });

    expect(customer.paymentTermDays, 30);
    expect(customer.invoiceCount, 4);
    expect(customer.debt, 250);
    expect(customer.overdueDebt, 125.5);
    expect(customer.overdueInvoiceCount, 2);
    expect(customer.pendingInvoiceCount, 3);

    final zero = BillingCustomer.fromJson({
      'id': 'zero',
      'name': 'Cliente',
      'commercial_name': '',
      'overdue_debt': '0',
      'overdue_invoice_count': '0',
    });
    expect(zero.overdueDebt, 0);
    expect(zero.overdueInvoiceCount, 0);

    final invalid = BillingCustomer.fromJson({
      'id': 'invalid',
      'name': 'Cliente',
      'commercial_name': '',
      'overdue_debt': 'no disponible',
      'overdue_invoice_count': 'NaN',
    });
    expect(invalid.overdueDebt, isNull);
    expect(invalid.overdueInvoiceCount, isNull);
  });

  testWidgets('el contador compacto no cubre el número del día',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 180));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 76,
          height: 76,
          child: CalendarDayCell(
            day: DateTime(2026, 8, 17),
            entries: [
              PaymentCalendarEntry(
                reminderId: 'r',
                facturaId: 'f',
                invoiceNumber: '1',
                cliente: 'Cliente',
                nombreComercial: 'Comercial',
                invoiceDate: DateTime(2026, 8, 1),
                reminderDate: DateTime(2026, 8, 17),
                balance: 10,
              )
            ],
            currentMonth: true,
            today: false,
            selected: false,
            compact: true,
            onTap: () {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final day = tester.getRect(find.text('17'));
    final badge = tester.getRect(find.text('1'));
    expect(day.top, lessThan(badge.top));
    expect(badge.width, lessThan(24));
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });
}
