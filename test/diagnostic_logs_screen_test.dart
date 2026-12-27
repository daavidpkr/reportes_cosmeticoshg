import 'package:cosmeticos_hg_reportes/screens/diagnostic_logs_screen.dart';
import 'package:cosmeticos_hg_reportes/services/diagnostic_logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Logs desplaza conjuntamente controles e historial en móvil',
      (tester) async {
    final now = DateTime(2026, 12, 26, 12);
    final entries = List<DiagnosticLogEntry>.generate(
      30,
      (index) => DiagnosticLogEntry(
        id: 'visual-$index',
        timestamp: now.subtract(Duration(minutes: index)),
        severity: DiagnosticSeverity.info,
        module: 'Prueba',
        code: 'VIS_$index',
        message: 'evento visual $index',
        solution: 'Solución de prueba',
        platform: 'test',
        appVersion: 'test',
        build: 1,
        repetitions: 1,
        firstSeen: now.subtract(Duration(minutes: index)),
        lastSeen: now.subtract(Duration(minutes: index)),
      ),
    );

    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        MaterialApp(home: DiagnosticLogsScreen(entriesForTesting: entries)));
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('No se pudieron'), findsNothing);

    final summaryFinder = find.text('Errores (24 h)', skipOffstage: false);
    final summaryBefore = tester.getTopLeft(summaryFinder).dy;
    final filtersBefore =
        tester.getTopLeft(find.text('Todas', skipOffstage: false)).dy;
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.drag(
        find.text('Todas', skipOffstage: false), const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 300));

    final summaryAfter = tester.getTopLeft(summaryFinder).dy;
    final filtersAfter =
        tester.getTopLeft(find.text('Todas', skipOffstage: false)).dy;
    expect(summaryAfter, lessThan(summaryBefore));
    expect(filtersAfter, lessThan(filtersBefore));
    expect(tester.takeException(), isNull);
  });
}
