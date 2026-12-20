import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/payment_completion.dart';
import 'package:flutter_test/flutter_test.dart';

FilaVenta _invoice({
  double sale = 100,
  String status = 'normal',
  List<Abono>? payments,
}) =>
    FilaVenta(
      numero: 1,
      referencia: 'org-a-001',
      venta: sale,
      operationalStatus: status,
      abonos: payments,
    );

void main() {
  test('uses integer cents and a safe monetary tolerance', () {
    expect(moneyCents(25.67), 2567);
    expect(moneyCents(100.005), 10001);
    expect(
      invoiceBalanceCents(_invoice(payments: [Abono(valor: 99.995)])),
      0,
    );
  });

  test('only the last payment completes the invoice', () {
    final before = _invoice(payments: [Abono(valor: 40), Abono(valor: 30)]);
    final afterPartial = _invoice(
      payments: [Abono(valor: 40), Abono(valor: 30), Abono(valor: 20)],
    );
    final afterFull = _invoice(
      payments: [Abono(valor: 40), Abono(valor: 30), Abono(valor: 30)],
    );
    expect(isFullPaymentTransition(before, afterPartial), isFalse);
    expect(isFullPaymentTransition(afterPartial, afterFull), isTrue);
    expect(isFullPaymentTransition(afterFull, afterFull), isFalse);
  });

  test('never treats initial, realtime, or cancelled state as a transition',
      () {
    final paid = _invoice(payments: [Abono(valor: 100)]);
    expect(isFullPaymentTransition(_invoice(), paid), isTrue);
    expect(isFullPaymentTransition(paid, paid), isFalse);
    expect(
      isFullPaymentTransition(
        _invoice(status: 'cancelled'),
        _invoice(status: 'cancelled', payments: [Abono(valor: 100)]),
      ),
      isFalse,
    );
    expect(
      isFullPaymentTransition(
        _invoice(),
        _invoice(status: 'pending_verification', payments: [Abono(valor: 100)]),
      ),
      isFalse,
    );
  });
}
