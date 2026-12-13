import 'package:cosmeticos_hg_reportes/screens/reporte/report_navigation_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('inicia en ventas y navega entre destinos primarios', () {
    final controller = ReportNavigationController();
    addTearDown(controller.dispose);

    expect(controller.destination, ReportDestination.sales);
    expect(controller.navigate(ReportDestination.clients), isTrue);
    expect(controller.destination, ReportDestination.clients);
    expect(controller.history, isEmpty);
  });

  test('conserva historial para destinos secundarios y permite volver', () {
    final controller = ReportNavigationController();
    addTearDown(controller.dispose);

    controller.navigate(ReportDestination.sellers);
    controller.navigate(ReportDestination.statistics);

    expect(controller.history,
        [ReportDestination.sales, ReportDestination.sellers]);
    expect(controller.goBack(), isTrue);
    expect(controller.destination, ReportDestination.sellers);
    expect(controller.goBack(), isTrue);
    expect(controller.destination, ReportDestination.sales);
  });

  test('volver desde un destino primario no cambia el estado', () {
    final controller = ReportNavigationController();
    addTearDown(controller.dispose);

    expect(controller.goBack(), isFalse);
    expect(controller.destination, ReportDestination.sales);
  });

  test('replace cambia destino y limpia el historial', () {
    final controller = ReportNavigationController();
    addTearDown(controller.dispose);

    controller.navigate(ReportDestination.sellers);
    controller.replace(ReportDestination.calendar);

    expect(controller.destination, ReportDestination.calendar);
    expect(controller.history, isEmpty);
    expect(controller.goBack(), isFalse);
  });
}
