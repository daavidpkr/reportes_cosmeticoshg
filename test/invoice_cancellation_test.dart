import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cosmeticos_hg_reportes/models/factura.dart';
import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';

const _invoice = Factura(
  cliente: 'N98 BYRON FABRICIO PESANTEZ',
  nombreComercial: '',
  fecha: '2026-10-24',
  secuencial: '000000880',
  total: 60.47,
);

void main() {
  test('normaliza códigos y etiquetas históricas, pero no ANUL', () {
    const catalog = [
      Vendedor(codigo: '001', nombre: 'Henry Giron'),
      Vendedor(codigo: '008', nombre: 'Esteban Tamayo'),
    ];
    expect(canonicalSellerCode('001', catalog), '001');
    expect(canonicalSellerCode('001 - Henry Giron', catalog), '001');
    expect(canonicalSellerCode('008 - Esteban Tamayo', catalog), '008');
    expect(canonicalSellerCode('ANUL', catalog), isNull);
    expect(canonicalSellerCode('ANULADA', catalog), isNull);
    expect(canonicalSellerCode('001 - Otro', catalog), isNull);
  });
  test('el importador envía el código canónico y no una etiqueta visible', () {
    final params = construirParametrosImportarFacturas(
      facturasAsignadas: [
        const FacturaAsignada(factura: _invoice, vendedor: '001'),
        const FacturaAsignada(factura: _invoice, vendedor: '008'),
      ],
      anio: 2026,
      mes: 10,
      requestId: '00000000-0000-0000-0000-000000000880',
    );
    final values = (params['p_invoices'] as List)
        .map((value) => (value as Map)['vendedor'])
        .toList();
    expect(values, ['001', '008']);
  });

  test('anulada y pendiente no usan vendedor ni pueden recibir pago', () {
    const cancelled = FacturaAsignada(
      factura: _invoice,
      vendedor: '',
      cancellation: InvoiceCancellation(
        status: InvoiceOperationalStatus.cancelled,
        method: InvoiceCancellationMethod.sri,
        confirmedAt: null,
      ),
    );
    expect(() => validarFacturasAsignadasParaImportacion([cancelled]),
        returnsNormally);
    expect(
        () => validarFacturasAsignadasParaImportacion([
              FacturaAsignada(
                factura: _invoice,
                vendedor: '',
                cancellation: const InvoiceCancellation(
                  status: InvoiceOperationalStatus.pendingVerification,
                ),
                pago: Abono(valor: 60.47),
              )
            ]),
        throwsFormatException);
  });

  test('migración histórica es trazable y elimina ANUL del vendedor', () {
    final sql = File(
            'supabase/migrations/20261209120000_separate_invoice_cancellation_state.sql')
        .readAsStringSync();
    expect(sql, contains('invoice_cancellation_audit'));
    expect(sql, contains("'legacy_seller_migration'"));
    expect(sql, contains('set vendedor = null'));
    expect(sql, contains('operational_status'));
  });
}
