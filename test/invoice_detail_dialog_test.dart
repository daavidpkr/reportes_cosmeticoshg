import 'dart:async';

import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/invoice_detail_dialog.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';
import 'package:cosmeticos_hg_reportes/theme/hg_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FilaVenta _invoice({String seller = '008 · Esteban'}) => FilaVenta(
      numero: 1,
      referencia: '000000707',
      cliente: 'GETY SALUD Y DIAGNÓSTICO S.A.S.',
      nombreComercial: 'FARMACITY',
      fecha: '26/08/2026',
      numeroFactura: '000000707',
      vendedor: seller,
      venta: 62.50,
      paymentTermDays: 60,
      abonos: [
        Abono(
          valor: 20,
          numeroRecibo: 1048,
          comentario: 'Pago parcial en efectivo',
          fecha: DateTime(2026, 9, 12),
        ),
      ],
    );

InvoiceDetailSnapshot _snapshot(FilaVenta invoice) => InvoiceDetailSnapshot(
      invoice: invoice,
      reportMonth: 'AGOSTO 2026',
      overdue: false,
      scheduledDate: DateTime(2026, 10, 26),
      nextCollectionDate: DateTime(2026, 10, 26),
      scheduleSource: 'manual',
    );

Widget _app({required Widget home}) => MaterialApp(
      theme:
          ThemeData.light().copyWith(extensions: const [HgThemeColors.light]),
      darkTheme:
          ThemeData.dark().copyWith(extensions: const [HgThemeColors.dark]),
      home: Scaffold(body: home),
    );

void main() {
  testWidgets(
      'muestra compartir comprobante solo para factura totalmente pagada',
      (tester) async {
    late BuildContext context;
    final paid = _invoice()
      ..abonos.first.valor = 20
      ..abonos.add(Abono(valor: 42.5));
    await tester.pumpWidget(_app(home: Builder(builder: (value) {
      context = value;
      return FilledButton(
        onPressed: () => showInvoiceDetailDialog(
          context,
          invoice: paid,
          loadDetail: (_) async => _snapshot(paid),
          onShareReceipt: (_) async => PaymentReceiptShareStatus.shared,
        ),
        child: const Text('Abrir'),
      );
    })));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('share-payment-receipt')), findsOneWidget);
    expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const ValueKey('share-payment-receipt')),
            )
            .onPressed,
        isNotNull);
  });

  testWidgets('comparte sin cerrar el detalle y muestra progreso',
      (tester) async {
    final sharing = Completer<void>();
    var calls = 0;
    late BuildContext context;
    final paid = _invoice()..abonos.first.valor = 62.50;
    await tester.pumpWidget(_app(home: Builder(builder: (value) {
      context = value;
      return FilledButton(
        onPressed: () => showInvoiceDetailDialog(
          context,
          invoice: paid,
          loadDetail: (_) async => _snapshot(paid),
          onShareReceipt: (_) async {
            calls++;
            await sharing.future;
            return PaymentReceiptShareStatus.shared;
          },
        ),
        child: const Text('Abrir'),
      );
    })));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('share-payment-receipt')));
    await tester.tap(find.byKey(const ValueKey('share-payment-receipt')));
    await tester.tap(find.byKey(const ValueKey('share-payment-receipt')),
        warnIfMissed: false);
    await tester.pump();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Generando comprobante...'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('share-payment-receipt')),
          )
          .onPressed,
      isNull,
    );
    expect(calls, 1);

    sharing.complete();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('un error al compartir conserva abierta la factura',
      (tester) async {
    late BuildContext context;
    final paid = _invoice()..abonos.first.valor = 62.50;
    await tester.pumpWidget(_app(home: Builder(builder: (value) {
      context = value;
      return FilledButton(
        onPressed: () => showInvoiceDetailDialog(
          context,
          invoice: paid,
          loadDetail: (_) async => _snapshot(paid),
          onShareReceipt: (_) async {
            throw StateError('temporary failure');
          },
        ),
        child: const Text('Abrir'),
      );
    })));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('share-payment-receipt')));
    await tester.tap(find.byKey(const ValueKey('share-payment-receipt')));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('No se pudo compartir el comprobante.'), findsOneWidget);
  });

  testWidgets('permite reintentar después de un resultado fallido',
      (tester) async {
    late BuildContext context;
    var calls = 0;
    final paid = _invoice()..abonos.first.valor = 62.50;
    await tester.pumpWidget(_app(home: Builder(builder: (value) {
      context = value;
      return FilledButton(
        onPressed: () => showInvoiceDetailDialog(
          context,
          invoice: paid,
          loadDetail: (_) async => _snapshot(paid),
          onShareReceipt: (_) async {
            calls++;
            return calls == 1
                ? PaymentReceiptShareStatus.failed
                : PaymentReceiptShareStatus.shared;
          },
        ),
        child: const Text('Abrir'),
      );
    })));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('share-payment-receipt')));
    await tester.tap(find.byKey(const ValueKey('share-payment-receipt')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('No se pudo compartir. Puedes reintentarlo.'),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('share-payment-receipt')));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('es modal también en Android y conserva margen exterior',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    late BuildContext context;
    await tester.pumpWidget(_app(home: Builder(builder: (value) {
      context = value;
      return FilledButton(
        onPressed: () => showInvoiceDetailDialog(
          context,
          invoice: _invoice(),
          loadDetail: (_) async => _snapshot(_invoice()),
          onPayment: () async {},
          onPayInFull: () async {},
          onReschedule: () async {},
        ),
        child: const Text('Abrir'),
      );
    })));

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
    final dialogRect =
        tester.getRect(find.byKey(const ValueKey('invoice-detail-modal')));
    expect(dialogRect.left, greaterThanOrEqualTo(10));
    expect(dialogRect.right, lessThanOrEqualTo(380));
    expect(dialogRect.height, lessThanOrEqualTo(700));
    expect(find.text('Factura 000000707'), findsOneWidget);
    expect(find.text('REF. 707'), findsOneWidget);
    expect(find.text('Abonada'), findsOneWidget);
  });

  testWidgets('enruta las acciones canónicas sin superponer modales',
      (tester) async {
    final calls = <String>[];
    late BuildContext context;
    Future<void> open() => showInvoiceDetailDialog(
          context,
          invoice: _invoice(),
          loadDetail: (_) async => _snapshot(_invoice()),
          onPayment: () async => calls.add('payment'),
          onEditPayment: (index) async => calls.add('edit:$index'),
          onPayInFull: () async => calls.add('full'),
          onReschedule: () async => calls.add('schedule'),
          onViewCustomerProfile: () async {
            calls.add('profile');
            return true;
          },
        );
    await tester.pumpWidget(_app(home: Builder(builder: (value) {
      context = value;
      return const SizedBox();
    })));

    for (final action in <(Key, String)>[
      (const ValueKey('add-payment-action'), 'payment'),
      (const ValueKey('edit-payment-0'), 'edit:0'),
      (const ValueKey('pay-in-full-action'), 'full'),
      (const ValueKey('edit-schedule'), 'schedule'),
      (const ValueKey('view-customer-profile'), 'profile'),
    ]) {
      unawaited(open());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(action.$1),
        250,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('invoice-detail-scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.byKey(action.$1));
      await tester.pumpAndSettle();
      expect(calls.last, action.$2);
      final staysOpen = action.$2 == 'payment' ||
          action.$2 == 'edit:0' ||
          action.$2 == 'full';
      expect(find.byType(Dialog), staysOpen ? findsOneWidget : findsNothing);
      if (staysOpen) {
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('ignora una carga obsoleta después de cerrar', (tester) async {
    final pending = Completer<InvoiceDetailSnapshot?>();
    late BuildContext context;
    await tester.pumpWidget(_app(home: Builder(builder: (value) {
      context = value;
      return FilledButton(
        onPressed: () => showInvoiceDetailDialog(
          context,
          invoice: _invoice(),
          loadDetail: (_) => pending.future,
        ),
        child: const Text('Abrir'),
      );
    })));
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('close-invoice-detail')));
    await tester.pumpAndSettle();
    pending.complete(_snapshot(_invoice()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
