import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/services/invoice_sequence_checker.dart';

void main() {
  test('detecta secuencia completa y conserva ceros iniciales', () {
    final result = analyzeInvoiceReferences(
      masterReferences: ['000000001', '000000002', '000000003'],
    );
    expect(result.missingCount, 0);
    expect(result.firstReference, '000000001');
    expect(result.lastReference, '000000003');
  });

  test('agrupa faltantes consecutivos y no inventa extremos', () {
    final result = analyzeInvoiceReferences(
      masterReferences: ['000000820', '000000826'],
    );
    expect(result.missingIntervals.single.start, 821);
    expect(result.missingIntervals.single.end, 825);
    expect(result.expectedCount, 7);
  });

  test('cuenta anuladas como existentes, duplicados e inválidos', () {
    final result = analyzeInvoiceReferences(
      masterReferences: ['001', '1', '002', 'ANULADA', ''],
    );
    expect(result.foundCount, 2);
    expect(result.duplicateCount, 1);
    expect(result.invalidReferences, containsAll(<String>['ANULADA', '']));
    expect(result.missingCount, 0);
  });

  test('normaliza una referencia compuesta solo por ceros', () {
    final result = analyzeInvoiceReferences(masterReferences: ['000', '001']);
    expect(result.foundCount, 2);
    expect(result.firstReference, '000');
    expect(result.missingCount, 0);
  });

  test('separa inconsistencias maestro/reporte', () {
    final result = analyzeInvoiceReferences(
      masterReferences: ['001', '002'],
      reportReferences: ['002', '003'],
    );
    expect(result.masterWithoutReport, ['001']);
    expect(result.reportWithoutMaster, ['003']);
  });

  test('soporta más de mil facturas sin expandir números', () {
    final result = analyzeInvoiceReferences(
      masterReferences: List.generate(1501, (index) => '${index + 1}'),
    );
    expect(result.foundCount, 1501);
    expect(
        expandInvoiceSequenceInterval(
          const InvoiceSequenceInterval(start: 1, end: 10000),
        ),
        isEmpty);
  });
}
