import 'package:cosmeticos_hg_reportes/screens/reporte_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('navegación Android intercambia Clientes y Cobros mensuales', () {
    expect(mobileReportNavigationLabels,
        ['Ventas', 'Búsqueda general', 'Clientes', 'Calendario']);
    expect(mobileReportMenuSectionLabels, ['Reportes mensuales', 'Catálogos']);
    expect(logoReportMenuLabels,
        ['Vendedores', 'Estadísticas', 'Logs y diagnóstico']);
    expect(mobileReportMenuSectionLabels, isNot(contains('Clientes')));
    expect(mobileReportMenuSectionLabels, isNot(contains('Búsqueda general')));
    expect(mobileReportNavigationLabels, isNot(contains('Cobros')));
  });
}
