import 'dart:typed_data';

import 'package:cosmeticos_hg_reportes/models/factura.dart';
import 'package:cosmeticos_hg_reportes/screens/carga_facturas_screen.dart';
import 'package:cosmeticos_hg_reportes/services/invoice_batch_importer.dart';
import 'package:cosmeticos_hg_reportes/services/invoice_file_preparer.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeImportRepository {
  final rows = <String, Map<String, dynamic>>{};

  Future<void> importAndReload(List<FacturaAsignada> assigned) async {
    final params = construirParametrosImportarFacturas(
      facturasAsignadas: assigned,
      anio: 2026,
      mes: 12,
      requestId: '00000000-0000-0000-0000-000000000030',
    );
    for (final raw in params['p_invoices'] as List) {
      final item = Map<String, dynamic>.from(raw as Map);
      rows[item['ref_fact'] as String] = {
        'ref_fact': item['ref_fact'],
        'vendedor': item['vendedor'],
      };
    }
  }

  Future<Map<String, dynamic>> reload(String reference) async =>
      Map<String, dynamic>.from(rows[reference]!);
}

ReviewableInvoice _invoice() => ReviewableInvoice(
      factura: const Factura(
        cliente: 'Cliente E2E',
        nombreComercial: 'Local E2E',
        fecha: '18/12/2026',
        secuencial: '903',
        total: 80,
      ),
      file: PreparedInvoiceXml(
        name: '903.xml',
        bytes: Uint8List(0),
        fromZip: false,
        sourceName: '903.xml',
      ),
    );

void main() {
  testWidgets(
      'selección, cambio de pestaña, pago e importación persisten el código 008',
      (tester) async {
    final invoice = _invoice();
    List<FacturaAsignada>? selectedFromUi;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () async {
                selectedFromUi = await showDialog<List<FacturaAsignada>>(
                  context: context,
                  builder: (_) => InvoiceReviewDialog(
                    review: InvoiceBatchReview(
                      invoices: [invoice],
                      issues: const [],
                      fileIssues: const [],
                    ),
                    requirePaymentTerms: true,
                    vendedores: const [
                      Vendedor(codigo: '001', nombre: 'Ana'),
                      Vendedor(codigo: '008', nombre: 'Esteban Tamayo'),
                    ],
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('seller-903')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('008 - Esteban Tamayo').last);
    await tester.pumpAndSettle();
    expect(invoice.vendedor, '008');

    await tester.enterText(find.byKey(const ValueKey('term-903')), '0');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-tab-1')));
    await tester.pumpAndSettle();

    tester
        .widget<OutlinedButton>(find.byKey(const ValueKey('paid-903')))
        .onPressed!
        .call();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(invoice.pago?.valor, 80);

    await tester.tap(find.byKey(const ValueKey('confirm-invoice-import')));
    await tester.pumpAndSettle();
    expect(selectedFromUi, hasLength(1));
    expect(selectedFromUi!.single.vendedor, '008');
    expect(selectedFromUi!.single.vendedor, isNot('Escog'));

    // The dialog's return value is the canonical hand-off to the repository.
    // Re-run the same action through a route so the fake can verify storage
    // and a second read, instead of asserting only the payload.
    final fake = _FakeImportRepository();
    await fake.importAndReload(selectedFromUi!);
    final persisted = await fake.reload('903');
    expect(persisted['vendedor'], '008');
    expect(persisted['vendedor'], isNot(anyOf('Escog', 'Seleccionar', '')));
    expect(persisted['vendedor'], isNot('008 - Esteban Tamayo'));
  });
}
