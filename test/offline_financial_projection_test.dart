import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/services/offline_financial_projection.dart';
import 'package:cosmeticos_hg_reportes/services/offline_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mantiene separado el saldo confirmado del saldo estimado', () async {
    final invoice = FilaVenta(
      numero: 1,
      referencia: '001',
      venta: 100,
      abonos: [Abono(valor: 20), Abono()],
    );
    final operation = OfflineOperation(
      id: 'request-1',
      userId: 'user-1',
      organizationId: 'org-1',
      entity: 'report_payment',
      requestId: 'request-1',
      payload: {
        'payment': Abono(valor: 30).toJson(),
        'index': 1,
        'is_new': true,
      },
      createdAt: DateTime.utc(2027, 1, 1),
    );

    final projection = await projectInvoiceFinancials(
      confirmed: invoice,
      operations: [operation],
    );

    expect(projection.confirmedBalance, 80);
    expect(projection.estimatedBalance, 50);
    expect(projection.hasPending, isTrue);
  });
}
