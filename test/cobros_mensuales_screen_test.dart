import 'package:cosmeticos_hg_reportes/screens/cobros_mensuales_view.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final summary = ReportesMensualesResumen(
    totalVentas: 24000,
    totalPorCobrar: 6000,
    facturasImplicadas: 48,
    meses: [
      for (var month = 1; month <= 12; month++)
        VentaMensual(
          anio: 2026,
          mes: month,
          valorVentas: 2000 + month * 20,
          valorPorCobrar: 500,
        )
    ],
  );

  testWidgets(
      'Reportes mensuales alinea tarjetas y reserva el scroll al detalle',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: CobrosMensualesView(loader: () async => summary),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Reportes mensuales'), findsOneWidget);
    expect(find.text('Ventas por mes'), findsOneWidget);
    expect(find.text('Detalle por mes'), findsOneWidget);
    expect(find.byKey(const Key('monthly-detail-scroll')), findsOneWidget);
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reportes mensuales móvil conserva un único scroll vertical',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: CobrosMensualesView(loader: () async => summary),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Reportes mensuales'), findsOneWidget);
    expect(find.text('Ventas por mes'), findsOneWidget);
    expect(find.byKey(const Key('monthly-detail-scroll')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
