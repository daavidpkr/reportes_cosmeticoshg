import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FilaVenta _invoice({
  double total = 25.67,
  String status = 'normal',
  List<Abono>? payments,
}) =>
    FilaVenta(
      numero: 1,
      referencia: '000000903',
      numeroFactura: '001-003-000000903',
      cliente: 'Cliente histórico',
      fecha: '10/12/2026',
      venta: total,
      operationalStatus: status,
      abonos: payments ??
          [
            Abono(valor: 10, numeroRecibo: 1, comentario: 'Inicial'),
            Abono(valor: 15.67, numeroRecibo: 2, comentario: 'Final'),
          ],
    );

void main() {
  test('permite factura antigua pagada con varios abonos', () {
    final invoice = _invoice();
    expect(PaymentReceiptEligibility.canShare(invoice), isTrue);
    expect(PaymentReceiptData(invoice: invoice).receiptNumber,
        'REC-001-003-000000903');
    expect(PaymentReceiptData(invoice: invoice).fileName,
        'comprobante_pago_001-003-000000903.png');
  });

  test('bloquea anulada, pendiente, saldo abierto y total inconsistente', () {
    expect(PaymentReceiptEligibility.canShare(_invoice(status: 'cancelled')),
        isFalse);
    expect(
        PaymentReceiptEligibility.canShare(
            _invoice(status: 'pending_verification')),
        isFalse);
    expect(
        PaymentReceiptEligibility.canShare(_invoice(
          payments: [Abono(valor: 20)],
        )),
        isFalse);
    expect(
        PaymentReceiptEligibility.canShare(_invoice(
          total: 25,
          payments: [Abono(valor: 25.01)],
        )),
        isFalse);
  });

  test('datos faltantes se representan como No disponible', () {
    final data =
        PaymentReceiptData(invoice: _invoice(payments: [Abono(valor: 25.67)]));
    expect(data.value(''), 'No disponible');
    expect(data.value('  '), 'No disponible');
  });

  testWidgets('widget aislado incluye abonos y no productos', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child:
            PaymentReceiptWidget(data: PaymentReceiptData(invoice: _invoice())),
      ),
    ));
    expect(find.text('Historial de abonos'), findsOneWidget);
    expect(find.textContaining('Inicial'), findsOneWidget);
    expect(find.textContaining('Final'), findsOneWidget);
    expect(find.text('Ver resumen de productos'), findsNothing);
  });
}
