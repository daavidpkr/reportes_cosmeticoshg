import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';
import 'package:cosmeticos_hg_reportes/widgets/payment_receipt_prompt.dart';

class FakeReceiptService extends PaymentReceiptPngService {
  FakeReceiptService(this.result, {this.completer});

  PaymentReceiptShareStatus result;
  Future<void> Function()? completer;
  int calls = 0;

  @override
  Future<PaymentReceiptShareStatus> share(
      FilaVenta invoice, BuildContext context) async {
    calls++;
    await completer?.call();
    return result;
  }
}

FilaVenta invoice() => FilaVenta(
      numero: 1,
      referencia: 'org-a-001',
      venta: 10,
      abonos: [Abono(valor: 10)],
    );

Future<void> _open(WidgetTester tester, FakeReceiptService service) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => FilledButton(
        onPressed: () => showPaymentReceiptPrompt(
          context,
          invoice(),
          service: service,
        ),
        child: const Text('Abrir'),
      ),
    ),
  ));
  await tester.tap(find.text('Abrir'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Ahora no closes the prompt without sharing', (tester) async {
    final service = FakeReceiptService(PaymentReceiptShareStatus.shared);
    await _open(tester, service);
    await tester.tap(find.byKey(const ValueKey('receipt-prompt-dismiss')));
    await tester.pumpAndSettle();
    expect(find.text('Factura pagada completamente'), findsNothing);
    expect(service.calls, 0);
  });

  testWidgets('sharing is single-flight and closes on success or cancellation',
      (tester) async {
    final service = FakeReceiptService(PaymentReceiptShareStatus.dismissed);
    final done = Completer<void>();
    service.completer = () => done.future;
    await _open(tester, service);
    await tester.tap(find.byKey(const ValueKey('receipt-prompt-share')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('receipt-prompt-share')));
    expect(service.calls, 1);
    done.complete();
    await tester.pumpAndSettle();
    expect(find.text('Factura pagada completamente'), findsNothing);
  });

  testWidgets('generation failure keeps the prompt open and allows retry',
      (tester) async {
    final service = FakeReceiptService(PaymentReceiptShareStatus.failed);
    await _open(tester, service);
    await tester.tap(find.byKey(const ValueKey('receipt-prompt-share')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Puedes reintentarlo'), findsOneWidget);
    service.result = PaymentReceiptShareStatus.shared;
    await tester.tap(find.byKey(const ValueKey('receipt-prompt-share')));
    await tester.pumpAndSettle();
    expect(service.calls, 2);
    expect(find.text('Factura pagada completamente'), findsNothing);
  });
}
