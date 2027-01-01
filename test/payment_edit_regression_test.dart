import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_payments_controller.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Payments extends ReportPaymentsService {
  int writes = 0;

  @override
  Future<FilaVenta> savePayment(FilaVenta row, String reportName) async {
    writes++;
    return FilaVenta.fromJson(row.toJson());
  }

  @override
  Future<FilaVenta> deletePayment(
    FilaVenta row,
    String reportName,
    int index,
    Abono expected,
  ) async =>
      FilaVenta.fromJson(row.toJson())..abonos.removeAt(index);
}

void main() {
  test('serializa y restaura la fecha programada efectiva', () {
    final row = FilaVenta(
      numero: 9,
      referencia: 'org-a-9',
      venta: 100,
      scheduledDate: DateTime(2026, 12, 31),
    );

    final restored = FilaVenta.fromJson(row.toJson());

    expect(restored.scheduledDate, DateTime(2026, 12, 31));
  });

  test('permite editar un abono existente aunque la factura esté pagada',
      () async {
    final service = _Payments();
    final controller = ReportPaymentsController(service: service);
    final row = FilaVenta(
      numero: 1,
      referencia: 'org-a-1',
      venta: 100,
      abonos: [Abono(valor: 100, numeroRecibo: 1)],
    );

    final result = await controller.save(
      row: row,
      reportName: '2026-12',
      index: 0,
      payment: Abono(valor: 90, numeroRecibo: 2),
    );

    expect(result.succeeded, isTrue);
    expect(row.abonos.single.valor, 90);
    expect(row.pagada, isFalse);
  });

  test(
      'los parámetros atómicos conservan los metadatos del índice seleccionado',
      () {
    final row = FilaVenta(numero: 4, referencia: 'org-a-4', venta: 50);
    final previous = Abono(
      valor: 20,
      numeroRecibo: 7,
      comentario: 'antes',
      fecha: DateTime(2026, 12, 19),
    );
    final next = Abono(
      valor: 25,
      numeroRecibo: 8,
      comentario: 'después',
      fecha: DateTime(2026, 12, 20),
    );
    final params = construirParametrosGuardarAbono(
      fila: row,
      mesReporte: '2026-12',
      indice: 1,
      anterior: previous,
      nuevo: next,
      esNuevo: false,
      requestId: '00000000-0000-0000-0000-000000000001',
    );

    expect(params['p_payment_index'], 1);
    expect(params['p_expected_amount'], 20);
    expect(params['p_new_amount'], 25);
    expect(params['p_expected_receipt'], 7);
    expect(params['p_new_receipt'], 8);
    expect(params['p_expected_date'], '2026-12-19');
    expect(params['p_new_date'], '2026-12-20');
  });

  test('reconoce una confirmación canónica aunque la RPC devuelva null', () {
    final esperado = Abono(
      valor: 12.50,
      numeroRecibo: 895,
      comentario: 'Pago exacto',
      fecha: DateTime(2026, 12, 20),
    );

    expect(abonoCoincideCanonico(Abono.fromJson(esperado.toJson()), esperado),
        isTrue);
  });

  test('rechaza la confirmación canónica si cambia la fecha', () {
    final esperado = Abono(
      valor: 12.50,
      numeroRecibo: 895,
      comentario: 'Pago exacto',
      fecha: DateTime(2026, 12, 20),
    );
    final remoto = Abono(
      valor: 12.50,
      numeroRecibo: 895,
      comentario: 'Pago exacto',
      fecha: DateTime(2026, 12, 19),
    );

    expect(abonoCoincideCanonico(remoto, esperado), isFalse);
  });
}
