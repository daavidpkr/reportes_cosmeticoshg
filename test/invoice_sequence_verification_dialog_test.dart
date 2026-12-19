import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/screens/invoice_sequence_verification_dialog.dart';
import 'package:cosmeticos_hg_reportes/services/invoice_sequence_checker.dart';

InvoiceSequenceCheckResult result({int found = 2}) =>
    InvoiceSequenceCheckResult(
      firstReference: '001',
      lastReference: '002',
      expectedCount: found,
      foundCount: found,
      duplicateCount: 0,
      invalidReferences: const [],
      missingIntervals: const [],
      masterWithoutReport: const [],
      reportWithoutMaster: const [],
      duplicateReferences: const [],
      displayWidth: 3,
      checkedAt: DateTime(2026),
    );

Widget host(Future<InvoiceSequenceCheckResult> Function() loader) =>
    MaterialApp(
      home: InvoiceSequenceVerificationDialog(loader: loader),
    );

void main() {
  testWidgets('muestra carga y luego resultados', (tester) async {
    final completer = Completer<InvoiceSequenceCheckResult>();
    await tester.pumpWidget(host(() => completer.future));
    expect(find.text('Cargando verificación…'), findsOneWidget);

    completer.complete(result());
    await tester.pumpAndSettle();
    expect(find.text('Secuencia completa'), findsOneWidget);
  });

  testWidgets('muestra estado vacío', (tester) async {
    await tester.pumpWidget(host(() async => result(found: 0)));
    await tester.pumpAndSettle();
    expect(find.text('No hay facturas registradas en la organización activa.'),
        findsOneWidget);
  });

  testWidgets('muestra error y permite reintentar', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(host(() async {
      attempts++;
      if (attempts == 1) throw StateError('fallo de prueba');
      return result();
    }));
    await tester.pumpAndSettle();
    expect(find.text('No fue posible verificar las facturas.'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Secuencia completa'), findsOneWidget);
  });
}
