import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/models/billing_customer.dart';
import 'package:cosmeticos_hg_reportes/config/organization_identity.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/payment_receipt_png_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

FilaVenta _invoice({
  String reference = '000000903',
  double total = 25.67,
  String status = 'normal',
  List<Abono>? payments,
}) =>
    FilaVenta(
      numero: 1,
      referencia: reference,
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
  test('el render de producción no depende de APIs debug-only', () {
    final source = File('lib/services/payment_receipt_png_service.dart')
        .readAsStringSync();
    expect(source, isNot(contains('debugNeedsPaint')));
    expect(source, contains('RenderRepaintBoundary'));
    expect(source, contains('endOfFrame'));
    expect(source, contains('logoImage: logoImage!'));
    expect(source, isNot(contains('Image.asset')));
  });

  testWidgets(
      'devuelve fallo controlado si el frame del Overlay sigue pendiente',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (value) {
        context = value;
        return const SizedBox();
      }),
    ));
    final service = PaymentReceiptPngService(
      invoiceLoader: (_) async => null,
      frameWaiter: () async {},
      organizationId: '',
    );

    final result = await service.share(_invoice(), context);

    expect(result, PaymentReceiptShareStatus.failed);
  });

  testWidgets('devuelve fallo controlado si el contexto fue desmontado',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (value) {
        context = value;
        return const SizedBox();
      }),
    ));
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final service = PaymentReceiptPngService(
      invoiceLoader: (_) async => null,
      organizationId: '',
    );

    final result = await service.share(_invoice(), context);

    expect(result, PaymentReceiptShareStatus.failed);
  });

  test('permite factura antigua pagada con varios abonos', () {
    final invoice = _invoice();
    expect(PaymentReceiptEligibility.canShare(invoice), isTrue);
    expect(PaymentReceiptData(invoice: invoice).receiptNumber,
        'REC-001-003-000000903');
    expect(PaymentReceiptData(invoice: invoice).fileName,
        'Comprobante-pago-total-001-003-000000903.png');
  });

  test('conserva la serie ecuatoriana y usa secuencial como fallback', () {
    final complete = _invoice()..numeroFactura = '002-014-000000895';
    final completeData = PaymentReceiptData(invoice: complete);
    expect(completeData.invoiceNumber, '002-014-000000895');
    expect(completeData.fileName, 'Comprobante-pago-total-000000903.png');

    final fallback = _invoice(reference: '895')..numeroFactura = '895';
    final fallbackData = PaymentReceiptData(invoice: fallback);
    expect(fallbackData.invoiceNumber, '000000895');
    expect(fallbackData.fileName, 'Comprobante-pago-total-000000895.png');

    final unsafe = _invoice(reference: '')..numeroFactura = '000000895<test>';
    expect(PaymentReceiptData(invoice: unsafe).fileName,
        'Comprobante-pago-total-000000895_test_.png');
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

  test('hidrata organización, cliente y pagos desde fuentes canónicas',
      () async {
    final canonical = _invoice(
      reference: '000000914',
      payments: [
        Abono(valor: 10, numeroRecibo: 41, comentario: 'Inicial')
          ..fecha = DateTime(2026, 12, 18),
        Abono(valor: 15.67, numeroRecibo: 42, comentario: 'Final')
          ..fecha = DateTime(2026, 12, 19),
      ],
    )..customerId = 'customer-914';
    final service = PaymentReceiptPngService(
      organizationId: '5d8b40ec-a782-47d5-bdd0-86bd70ff1a9c',
      invoiceLoader: (reference) async {
        expect(reference, '000000914');
        return InvoiceDetailSnapshot(
          invoice: canonical,
          reportMonth: '2026-12',
          overdue: false,
        );
      },
      customerLoader: (customerId, organizationId) async {
        expect(customerId, 'customer-914');
        return const BillingCustomer(
          id: 'customer-914',
          name: 'Cliente 914',
          commercialName: '',
          paymentTermDays: null,
          buyerIdentification: '0102030405',
          address: 'Dirección canónica',
          phone: '0999999999',
        );
      },
    );

    final data = await service.hydrate(_invoice(
      reference: '000000914',
      payments: [Abono(valor: 25.67)],
    ));
    expect(data.invoice.referencia, '000000914');
    expect(data.organization.legalName, 'GIRON SOTO HENRY FABIAN');
    expect(data.organization.taxId, '1103433114001');
    expect(data.organization.address, 'Parroquia Tarqui, barrio Las Américas');
    expect(data.customerIdentification, '0102030405');
    expect(data.customerAddress, 'Dirección canónica');
    expect(data.customerPhone, '0999999999');
  });

  test('000000720 conserva el fallback empresarial aunque falte el diálogo',
      () async {
    final service = PaymentReceiptPngService(
      invoiceLoader: (_) async => InvoiceDetailSnapshot(
        invoice: _invoice(reference: '000000720'),
        reportMonth: '2026-12',
        overdue: false,
        organizationId: null,
      ),
      organizationLoader: (_) async => null,
      customerLoader: (_, __) async => null,
    );

    final data = await service.hydrate(_invoice(reference: '000000720'));
    expect(data.organization.displayName, 'Cosméticos HG');
    expect(data.organization.legalName, 'GIRON SOTO HENRY FABIAN');
    expect(data.organization.taxId, '1103433114001');
    expect(data.organization.address, 'Parroquia Tarqui, barrio Las Américas');
    expect(data.organization.commercialName, isEmpty);
  });

  test('la organización canónica de la factura gana al contexto del acceso',
      () async {
    final service = PaymentReceiptPngService(
      organizationId: 'otra-organizacion',
      invoiceLoader: (_) async => InvoiceDetailSnapshot(
        invoice: _invoice(reference: '000000914'),
        reportMonth: '2026-12',
        overdue: false,
        organizationId: OrganizationIdentity.cosmeticosHgId,
      ),
      customerLoader: (_, organizationId) async {
        expect(organizationId, OrganizationIdentity.cosmeticosHgId);
        return null;
      },
    );

    final data = await service.hydrate(_invoice(reference: '000000914'));
    expect(data.organization, OrganizationIdentity.cosmeticosHg);
  });

  test('no cruza clientes entre organizaciones y conserva ausentes', () async {
    final customerByOrg = <String, BillingCustomer>{
      'org-a/customer-a': const BillingCustomer(
        id: 'customer-a',
        name: 'A',
        commercialName: '',
        paymentTermDays: null,
        phone: '111',
      ),
      'org-b/customer-a': const BillingCustomer(
        id: 'customer-a',
        name: 'B',
        commercialName: '',
        paymentTermDays: null,
        address: 'B',
      ),
    };
    Future<PaymentReceiptData> load(String org) => PaymentReceiptPngService(
          organizationId: org,
          invoiceLoader: (_) async => InvoiceDetailSnapshot(
            invoice: _invoice()..customerId = 'customer-a',
            reportMonth: '',
            overdue: false,
          ),
          customerLoader: (id, organizationId) async =>
              customerByOrg['$org/$id'],
        ).hydrate(_invoice());

    final a = await load('org-a');
    final b = await load('org-b');
    expect(a.customerPhone, '111');
    expect(a.customerAddress, '');
    expect(b.customerPhone, '');
    expect(b.customerAddress, 'B');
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
    expect(find.text('Detalle de abonos'), findsOneWidget);
    expect(find.textContaining('Inicial'), findsOneWidget);
    expect(find.textContaining('Final'), findsOneWidget);
    expect(find.text('Ver resumen de productos'), findsNothing);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.textContaining('2 abonos'), findsOneWidget);
  });

  testWidgets('cliente incompleto muestra una sola leyenda de contacto',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child: PaymentReceiptWidget(
          data: PaymentReceiptData(
            invoice: _invoice(payments: [Abono(valor: 25.67)]),
            organization: OrganizationIdentity.cosmeticosHg,
            customer: const BillingCustomer(
              id: 'customer-incomplete',
              name: 'Cliente incompleto',
              commercialName: '',
              paymentTermDays: null,
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Identificación'), findsNothing);
    expect(find.text('Teléfono'), findsNothing);
    expect(find.text('No disponible'), findsNothing);
  });

  testWidgets('PNG presenta campos simplificados y textos consistentes',
      (tester) async {
    final invoice = _invoice()..nombreComercial = 'Establecimiento largo';
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child: PaymentReceiptWidget(
          data: PaymentReceiptData(
            invoice: invoice,
            customer: const BillingCustomer(
              id: 'customer',
              name: 'Cliente',
              commercialName: '',
              paymentTermDays: null,
              buyerIdentification: '0102030405',
              phone: '0999999999',
              address: 'No debe aparecer',
            ),
          ),
        ),
      ),
    ));
    expect(find.text('Establecimiento largo'), findsOneWidget);
    expect(find.text('Dirección'), findsNothing);
    expect(find.text('Moneda'), findsNothing);
    expect(find.textContaining('Código determinístico'), findsNothing);
    expect(find.text('Pago total recibido de la factura 001-003-000000903.'),
        findsOneWidget);
    expect(find.text('¡Gracias por tu compra!'), findsOneWidget);
    expect(find.textContaining('no reemplaza la factura electrónica'),
        findsOneWidget);
  });

  test('decodifica el logo y conserva píxeles visibles en dos PNG', () async {
    Future<Uint8List> captureLogo() async {
      final logo = await PaymentReceiptPngService.loadLogoImage();
      try {
        final bytes = await logo.toByteData(format: ui.ImageByteFormat.png);
        if (bytes == null || bytes.lengthInBytes == 0) {
          throw StateError('PNG de prueba vacío');
        }
        return bytes.buffer.asUint8List();
      } finally {
        logo.dispose();
      }
    }

    final first = await captureLogo();
    final second = await captureLogo();
    expect(await _logoPixels(first), greaterThan(100));
    expect(await _logoPixels(second), greaterThan(100));
  });

  testWidgets('formatea fecha total y singular con fecha ausente',
      (tester) async {
    final invoice = _invoice(payments: [
      Abono(valor: 25.67, numeroRecibo: 9)..fecha = DateTime(2026, 12, 19),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child: PaymentReceiptWidget(
          data: PaymentReceiptData(invoice: invoice),
        ),
      ),
    ));
    expect(find.text('19/12/2026'), findsNWidgets(2));
    expect(find.textContaining('1 abono'), findsOneWidget);
    expect(find.text('Fecha de pago total'), findsOneWidget);
  });

  testWidgets('muestra guion cuando falta la fecha semántica del abono',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child: PaymentReceiptWidget(
          data: PaymentReceiptData(
            invoice: _invoice(payments: [Abono(valor: 25.67)]),
          ),
        ),
      ),
    ));
    expect(find.text('—'), findsWidgets);
    expect(find.textContaining('Fecha no registrada'), findsNothing);
  });
  testWidgets('usa la fecha del abono canonico que completa el total',
      (tester) async {
    final invoice = _invoice(total: 25.67, payments: [
      Abono(valor: 5, numeroRecibo: 1)..fecha = DateTime(2026, 12, 19),
      Abono(valor: 5, numeroRecibo: 2)..fecha = DateTime(2026, 12, 1),
      Abono(valor: 15.67, numeroRecibo: 3)..fecha = DateTime(2026, 12, 2),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child: PaymentReceiptWidget(data: PaymentReceiptData(invoice: invoice)),
      ),
    ));

    expect(find.text('Fecha de pago total'), findsOneWidget);
    expect(find.text('02/12/2026'), findsWidgets);
  });

  testWidgets('el abono individual muestra saldo actual y solo su movimiento',
      (tester) async {
    final invoice = _invoice(total: 100, payments: [
      Abono(valor: 20, numeroRecibo: 10, comentario: 'Primero')
        ..fecha = DateTime(2026, 12, 20),
      Abono(valor: 30, numeroRecibo: 11, comentario: 'Segundo')
        ..fecha = DateTime(2026, 12, 21),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        child: PaymentReceiptWidget(
          data: PaymentReceiptData(invoice: invoice, paymentIndex: 0),
        ),
      ),
    ));

    expect(find.text('Comprobante de abono'), findsOneWidget);
    expect(find.text('ABONO REGISTRADO'), findsOneWidget);
    expect(find.text('PAGADA EN SU TOTALIDAD'), findsNothing);
    expect(find.text('Primero'), findsOneWidget);
    expect(find.text('Segundo'), findsNothing);
    expect(find.text('Saldo actual'), findsOneWidget);
    expect(find.textContaining('50,00'), findsWidgets);
    expect(find.textContaining('80,00'), findsNothing);
  });
}

Future<int> _logoPixels(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) return 0;
      var visible = 0;
      const left = 0;
      const top = 0;
      final right = image.width;
      final bottom = image.height;
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final offset = (y * image.width + x) * 4;
          final red = pixels.getUint8(offset);
          final green = pixels.getUint8(offset + 1);
          final blue = pixels.getUint8(offset + 2);
          if (red < 245 || green < 245 || blue < 245) visible++;
        }
      }
      return visible;
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
