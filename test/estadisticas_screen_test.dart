import 'package:cosmeticos_hg_reportes/screens/estadisticas_screen.dart';
import 'package:cosmeticos_hg_reportes/services/estadisticas_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixture = EstadisticasData(
    const [
      PeriodoEstadisticas.mes(2026, 1),
      PeriodoEstadisticas.mes(2026, 2),
      PeriodoEstadisticas.mes(2026, 3),
      PeriodoEstadisticas.mes(2026, 4),
    ],
    [
      for (var month = 1; month <= 4; month++)
        for (var index = 0; index < 3; index++)
          RegistroEstadistico(
            anio: 2026,
            mes: month,
            referencia: '000000${month * 10 + index}',
            cliente: 'Cliente $index',
            fecha: '2026-${month.toString().padLeft(2, '0')}-10',
            vendedor: 'Vendedor $index',
            esmaltes: 2 + index,
            venta: 100 + index * 20,
            cobrado: 60 + index * 10,
          ),
    ],
  );

  testWidgets('Estadísticas conserva la matriz completa en escritorio',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: EstadisticasScreen(loader: () async => fixture),
      ),
    ));
    await tester.pumpAndSettle();

    for (final label in [
      'Estadísticas',
      'VENTAS TOTALES',
      'FACTURAS',
      'CLIENTES',
      'ESMALTES',
      'TICKET PROMEDIO',
      'Evolución de ventas y cobros',
      'Estado de cobranza',
      'Indicadores de clientes',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('Estadísticas no desborda en móvil', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: EstadisticasScreen(loader: () async => fixture),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Estadísticas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
