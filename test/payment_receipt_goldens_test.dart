import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FilaVenta _goldenInvoice(
        {required double total, required List<Abono> payments}) =>
    FilaVenta(
      numero: 1,
      referencia: '000000904',
      numeroFactura: '001-003-000000904',
      cliente: 'Cliente de prueba con nombre extenso y tildes: Ñandú',
      nombreComercial: 'Establecimiento comercial de prueba muy extenso',
      fecha: '2026-12-01',
      venta: total,
      operationalStatus: 'normal',
      abonos: payments,
    );

Future<void> _pumpGolden(
  WidgetTester tester,
  String fileName,
  PaymentReceiptData data, {
  Map<String, String> bankImages = const {},
}) async {
  await tester.binding.setSurfaceSize(const Size(1000, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    home: SingleChildScrollView(
      child: PaymentReceiptWidget(
        data: data,
        bankImages: bankImages,
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await expectLater(find.byType(PaymentReceiptWidget),
      matchesGoldenFile('goldens/$fileName'));
}

void main() {
  testWidgets('golden comprobante individual pendiente', (tester) async {
    final invoice = _goldenInvoice(total: 109.24, payments: [
      Abono(valor: 60, numeroRecibo: 1, comentario: 'Abono inicial')
        ..fecha = DateTime(2026, 12, 20),
    ]);
    await _pumpGolden(tester, 'receipt_individual_pending.png',
        PaymentReceiptData(invoice: invoice, paymentIndex: 0));
  });

  testWidgets('golden comprobante individual histórico', (tester) async {
    final invoice = _goldenInvoice(total: 109.24, payments: [
      Abono(valor: 60, numeroRecibo: 2, comentario: 'Primer movimiento')
        ..fecha = DateTime(2026, 11, 2),
      Abono(valor: 20, numeroRecibo: 3, comentario: 'Pago posterior')
        ..fecha = DateTime(2026, 12, 20),
    ]);
    await _pumpGolden(tester, 'receipt_individual_historical.png',
        PaymentReceiptData(invoice: invoice, paymentIndex: 0));
  });

  testWidgets('golden pago total mediante un abono', (tester) async {
    final invoice = _goldenInvoice(total: 234.60, payments: [
      Abono(valor: 234.60, numeroRecibo: 4, comentario: 'Pago completo')
        ..fecha = DateTime(2026, 12, 21),
    ]);
    await _pumpGolden(tester, 'receipt_total_one_payment.png',
        PaymentReceiptData(invoice: invoice));
  });

  testWidgets('golden pago total mediante varios abonos', (tester) async {
    final invoice = _goldenInvoice(total: 109.24, payments: [
      Abono(valor: 60, numeroRecibo: 5)..fecha = DateTime(2026, 12, 20),
      Abono(valor: 49.24, numeroRecibo: 6)..fecha = DateTime(2026, 12, 21),
    ]);
    await _pumpGolden(tester, 'receipt_total_multiple_payments.png',
        PaymentReceiptData(invoice: invoice));
  });

  testWidgets('golden pago mediante cheque con logo', (tester) async {
    final invoice = _goldenInvoice(total: 80, payments: [
      Abono(
        valor: 80,
        numeroRecibo: 7,
        metodoPago: 'cheque',
        numeroCheque: 'CH-2026-007',
        bancoEmisorCheque: 'pichincha',
        comentario: 'Cheque recibido',
      )
        ..fecha = DateTime(2026, 12, 22)
        ..fechaCheque = DateTime(2026, 12, 21),
    ]);
    final bankImages =
        await PaymentReceiptPngService.loadBankImages(['pichincha']);
    await _pumpGolden(tester, 'receipt_check_with_bank_logo.png',
        PaymentReceiptData(invoice: invoice),
        bankImages: bankImages);
  });

  testWidgets('golden múltiples movimientos y datos largos', (tester) async {
    final invoice = _goldenInvoice(total: 12345.67, payments: [
      Abono(valor: 1000, numeroRecibo: 8, comentario: 'Transferencia inicial')
        ..fecha = DateTime(2026, 12, 1)
        ..metodoPago = 'transferencia',
      Abono(valor: 2345.67, numeroRecibo: 9, comentario: 'Efectivo')
        ..fecha = DateTime(2026, 12, 10)
        ..metodoPago = 'efectivo',
      Abono(valor: 9000, numeroRecibo: 10, comentario: 'Último abono')
        ..fecha = DateTime(2026, 12, 20)
        ..metodoPago = 'transferencia',
    ]);
    await _pumpGolden(tester, 'receipt_long_multiple_movements.png',
        PaymentReceiptData(invoice: invoice));
  });
}
