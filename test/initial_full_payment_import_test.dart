import 'dart:io';
import 'dart:typed_data';

import 'package:cosmeticos_hg_reportes/models/factura.dart';
import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/carga_facturas_screen.dart';
import 'package:cosmeticos_hg_reportes/services/invoice_batch_importer.dart';
import 'package:cosmeticos_hg_reportes/services/invoice_file_preparer.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';
import 'package:cosmeticos_hg_reportes/widgets/hg_menu_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _invoice = Factura(
  cliente: 'Cliente pago completo',
  nombreComercial: 'Local',
  fecha: '24/10/2026',
  secuencial: '900',
  total: 123.45,
);

ReviewableInvoice _reviewable() => ReviewableInvoice(
      factura: _invoice,
      file: PreparedInvoiceXml(
        name: '900.xml',
        bytes: Uint8List(0),
        fromZip: false,
        sourceName: '900.xml',
      ),
    )
      ..vendedor = '01'
      ..termEstablished = true
      ..paymentTermDays = 30;

Future<void> _showReview(
  WidgetTester tester,
  ReviewableInvoice invoice,
) async {
  await tester.binding.setSurfaceSize(const Size(900, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: InvoiceReviewDialog(
          review: InvoiceBatchReview(
            invoices: [invoice],
            issues: const [],
            fileIssues: const [],
          ),
          requirePaymentTerms: true,
          vendedores: const [Vendedor(codigo: '01', nombre: 'Ana')],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _registerPayment(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('paid-900')));
  await tester.pumpAndSettle();
  final amount = tester.widget<TextFormField>(
    find.byKey(const ValueKey('payment-amount')),
  );
  expect(amount.controller!.text, '123.45');
  expect(
    tester
        .widget<EditableText>(find.descendant(
          of: find.byKey(const ValueKey('payment-amount')),
          matching: find.byType(EditableText),
        ))
        .readOnly,
    isTrue,
  );
  await tester.enterText(
    find.byKey(const ValueKey('payment-receipt')),
    '4587',
  );
  await tester.tap(find.byKey(const ValueKey('add-payment-comment')));
  await tester.pump();
  await tester.enterText(
    find.byKey(const ValueKey('payment-comment')),
    'Transferencia',
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('registra, muestra, edita y quita el pago antes de importar',
      (tester) async {
    final invoice = _reviewable();
    await _showReview(tester, invoice);
    await _registerPayment(tester);

    expect(find.text('Se importará pagada'), findsOneWidget);
    expect(invoice.pago?.valor, 123.45);
    expect(invoice.pago?.numeroRecibo, 4587);
    expect(invoice.pago?.comentario, 'Transferencia');

    await tester.tap(find.byKey(const ValueKey('edit-payment-900')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('payment-receipt')),
      '5001',
    );
    await tester.enterText(
      find.byKey(const ValueKey('payment-comment')),
      'Depósito editado',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(invoice.pago?.comentario, 'Depósito editado');
    expect(invoice.pago?.numeroRecibo, 5001);
    expect(invoice.pago?.valor, 123.45);

    await tester.tap(find.byKey(const ValueKey('remove-payment-900')));
    await tester.pumpAndSettle();
    expect(find.text('Quitar pago completo'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Quitar pago'));
    await tester.pumpAndSettle();
    expect(invoice.pago, isNull);
    expect(find.byKey(const ValueKey('paid-900')), findsOneWidget);
  });

  testWidgets('ANUL exige confirmación y elimina el pago al aceptarla',
      (tester) async {
    final invoice = _reviewable();
    await _showReview(tester, invoice);
    await _registerPayment(tester);

    final seller = tester.widget<HgSelectField<String>>(
      find.byKey(const ValueKey('seller-900')),
    );
    seller.onChanged!('ANUL');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Conservar pago'));
    await tester.pumpAndSettle();
    expect(invoice.vendedor, '01');
    expect(invoice.pago, isNotNull);

    tester
        .widget<HgSelectField<String>>(
          find.byKey(const ValueKey('seller-900')),
        )
        .onChanged!('ANUL');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Quitar pago'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar estado'));
    await tester.pumpAndSettle();
    expect(invoice.vendedor, isNull);
    expect(invoice.pago, isNull);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('paid-900')))
          .onPressed,
      isNull,
    );
  });

  test('serializa un pago canónico y rechaza pago con ANUL', () {
    final paid = FacturaAsignada(
      factura: _invoice,
      vendedor: '01',
      paymentTermDays: 30,
      pago: Abono(
        valor: 123.45,
        numeroRecibo: 4587,
        comentario: 'Transferencia',
      ),
    );
    final params = construirParametrosImportarFacturas(
      facturasAsignadas: [paid],
      anio: 2026,
      mes: 10,
      requestId: '00000000-0000-0000-0000-000000000010',
    );
    final payload = (params['p_invoices'] as List).single;
    expect(payload['abonos'], [123.45]);
    expect(payload['numeros_recibo'], [4587]);
    expect(payload['comentarios_abonos'], ['Transferencia']);
    expect(
        () => validarFacturasAsignadasParaImportacion([paid]), returnsNormally);
    expect(
      () => verificarVendedoresPersistidos(
        esperadas: [paid],
        persistidas: const [
          {
            'ref_fact': '900',
            'vendedor': '01',
            'abonos': [123.45],
            'numeros_recibo': [4587],
            'comentarios_abonos': ['Transferencia'],
          },
        ],
      ),
      returnsNormally,
    );
    expect(
      () => verificarVendedoresPersistidos(
        esperadas: [paid],
        persistidas: const [
          {
            'ref_fact': '900',
            'vendedor': '01',
            'abonos': [],
            'numeros_recibo': [],
            'comentarios_abonos': [],
          },
        ],
      ),
      throwsStateError,
    );
    expect(
      () => validarFacturasAsignadasParaImportacion([
        FacturaAsignada(
          factura: _invoice,
          vendedor: 'ANUL',
          pago: Abono(valor: 123.45),
        ),
      ]),
      throwsFormatException,
    );
  });

  test('la migración mantiene atomicidad e idempotencia del RPC', () {
    final sql = File(
      'supabase/migrations/'
      '20261024120000_atomic_full_payment_invoice_import.sql',
    ).readAsStringSync();
    expect(sql.trimLeft(), startsWith('begin;'));
    expect(sql.trimRight(), endsWith('commit;'));
    expect(sql, contains('and er.request_id = p_request_id'));
    expect(sql, contains("'import_monthly_invoices'"));
    expect(sql, contains('Validate the complete batch before any'));
    expect(sql, contains("else '[]'::jsonb"));
    expect(sql, contains('elsif public.sync_enterprise_reminder'));
  });

  test('asignacion masiva conserva unicamente los codigos 001 y 008', () {
    const invoices = [
      FacturaAsignada(factura: _invoice, vendedor: '001'),
      FacturaAsignada(
        factura: Factura(
          cliente: 'Cliente 2',
          nombreComercial: 'Local 2',
          fecha: '24/10/2026',
          secuencial: '901',
          total: 50,
        ),
        vendedor: '008',
      ),
    ];
    final payload = construirParametrosImportarFacturas(
      facturasAsignadas: invoices,
      anio: 2026,
      mes: 10,
      requestId: '00000000-0000-0000-0000-000000000011',
    );
    expect((payload['p_invoices'] as List).map((row) => row['vendedor']),
        ['001', '008']);
    validarVendedoresContraCatalogo(
      facturas: invoices,
      codigosCatalogo: const ['001', '008'],
    );
  });

  test('catalogo invalido rechaza todo el lote y muestra referencias', () {
    const invalid = FacturaAsignada(factura: _invoice, vendedor: 'Escog');
    expect(
      () => validarVendedoresContraCatalogo(
        facturas: [invalid],
        codigosCatalogo: const ['001', '008'],
      ),
      throwsA(isA<FormatException>()
          .having((error) => error.message, 'message', contains('900'))),
    );
  });
}
