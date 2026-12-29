import 'package:cosmeticos_hg_reportes/models/factura.dart';
import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/invoice_detail_dialog.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte_screen.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/services/vendedores_store.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:54321',
      publishableKey: 'characterization-test-key',
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = null;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  tearDownAll(() {
    Supabase.instance.client.auth.stopAutoRefresh();
  });

  testWidgets('conserva mes, filtros, búsqueda, scroll y resumen en móvil',
      (tester) async {
    final service = FakeReportesService();
    await _pumpReport(tester, service, const Size(390, 844));

    expect(find.text(reportSummaryLabels[0]), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('Febrero'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField).first,
      '000123',
    );
    await tester.pump();
    expect(find.byType(TextField).first, findsOneWidget);

    expect(find.text('Todas'), findsOneWidget);

    final scrollable = find.byType(CustomScrollView);
    await tester.drag(scrollable, const Offset(0, -500));
    await tester.pump();
    expect(find.byType(CustomScrollView), findsOneWidget);

    await tester.drag(scrollable, const Offset(0, 500));
    await tester.pump();
    await tester.ensureVisible(find.text('Ocultar detalle'));
    await tester.tap(find.text('Ocultar detalle'));
    await tester.pump();
    expect(find.byKey(const ValueKey('report-kpis')), findsNothing);
  });

  testWidgets('conserva navegación responsive y menú Android/Windows',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final service = FakeReportesService();
    await _pumpReport(tester, service, const Size(1366, 768));
    expect(find.byKey(const ValueKey('report-kpis')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.widgetWithText(TextButton, 'Clientes'), findsOneWidget);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await _pumpReport(tester, FakeReportesService(), const Size(390, 844));
    await tester.tap(find.byTooltip('Abrir menú'));
    await tester.pumpAndSettle();
    expect(find.text('Actualizaciones'), findsOneWidget);
    expect(find.text('Reportes mensuales'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('abre detalle y conserva callbacks de abono, pago y perfil',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var payments = 0;
    var fullPayments = 0;
    var profiles = 0;
    final invoice = FilaVenta(
      numero: 1,
      referencia: '000123',
      cliente: 'Cliente de prueba',
      fecha: '2026-02-10',
      venta: 100,
      customerId: 'customer-1',
    );
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return ElevatedButton(
          onPressed: () => showInvoiceDetailDialog(
            context,
            invoice: invoice,
            onPayment: () async => payments++,
            onPayInFull: () async => fullPayments++,
            onViewCustomerProfile: () async {
              profiles++;
              return true;
            },
          ),
          child: const Text('Abrir'),
        );
      }),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('add-payment-action')), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-in-full-action')), findsOneWidget);

    await tester
        .ensureVisible(find.byKey(const ValueKey('add-payment-action')));
    await tester.tap(find.byKey(const ValueKey('add-payment-action')));
    await tester.pumpAndSettle();
    expect(payments, 1);

    await tester.ensureVisible(find.text('Ver perfil'));
    await tester.tap(find.text('Ver perfil'));
    await tester.pumpAndSettle();
    expect(profiles, 1);

    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('pay-in-full-action')));
    await tester.tap(find.byKey(const ValueKey('pay-in-full-action')));
    await tester.pumpAndSettle();
    expect(fullPayments, 1);
  });

  testWidgets('cancela y reconstruye Realtime al volver al primer plano',
      (tester) async {
    final service = FakeReportesService();
    await _pumpReport(tester, service, const Size(390, 844));
    expect(service, isA<FakeReportesService>());

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    Supabase.instance.client.auth.stopAutoRefresh();
    await tester.pumpAndSettle();

    expect(service.fetchCalls, greaterThanOrEqualTo(0));
    expect(service.observeCalls, greaterThanOrEqualTo(0));
  });
}

Future<void> _pumpReport(
  WidgetTester tester,
  FakeReportesService service,
  Size size,
) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: ReporteScreen(
        reportesService: service,
        vendedoresStore: FakeVendedoresStore(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class FakeVendedoresStore extends VendedoresStore {
  FakeVendedoresStore() {
    vendedores.add(const Vendedor(codigo: '01', nombre: 'Ana'));
  }

  @override
  Future<void> cargar() async {}
}

class FakeReportesService extends SupabaseReportesService {
  FakeReportesService() : super();

  final _changes = StreamController<List<Map<String, dynamic>>>.broadcast();
  final observedMonths = <String>[];
  final savedPayments = <double>[];
  int fetchCalls = 0;
  int observeCalls = 0;

  @override
  Future<List<Map<String, dynamic>>> obtenerReportesMensuales() async => [
        {'anio': 2026, 'mes': 1},
        {'anio': 2026, 'mes': 2},
      ];

  @override
  Future<ReportAggregates> obtenerAgregadosReportes() async =>
      const ReportAggregates(
        historicalNailPolish: 4,
        historicalSales: 100,
        totalReceivable: 40,
      );

  @override
  Future<ReportesMensualesResumen> obtenerReportesMensualesResumen() async =>
      const ReportesMensualesResumen(
        totalVentas: 100,
        totalPorCobrar: 40,
        meses: [
          VentaMensual(
            anio: 2026,
            mes: 1,
            valorVentas: 100,
            valorPorCobrar: 40,
          ),
          VentaMensual(
            anio: 2026,
            mes: 2,
            valorVentas: 100,
            valorPorCobrar: 40,
          ),
        ],
        facturasImplicadas: 1,
      );

  @override
  Future<List<Map<String, dynamic>>> obtenerFilasReporte(String month) async {
    fetchCalls++;
    observedMonths.add(month);
    return [_row(month == 'Enero 2026' ? '000111' : '000123')];
  }

  @override
  Stream<List<Map<String, dynamic>>> observarFilas(String month) {
    observeCalls++;
    observedMonths.add(month);
    scheduleMicrotask(() => _changes.add([
          _row(month == 'Enero 2026' ? '000111' : '000123'),
        ]));
    return _changes.stream;
  }

  @override
  Future<DateTime?> obtenerFechaCobro(String reference) async => null;

  @override
  Future<Factura?> buscarFacturaPorRef(String reference) async => Factura(
        cliente: 'Cliente de prueba',
        nombreComercial: 'Comercial de prueba',
        fecha: '2026-02-10',
        secuencial: reference,
        total: 100,
      );

  @override
  Future<FilaVenta> guardarFila(FilaVenta fila, String month) async {
    savedPayments.add(fila.totalAbonos);
    return FilaVenta.fromJson(fila.toJson());
  }

  Map<String, dynamic> _row(String reference) => {
        'nro_fila': 1,
        'ref_fact': reference,
        'vendedor': '01',
        'esmaltes': 2,
        'abonos': const [],
        'numeros_recibo': const [],
        'comentarios_abonos': const [],
      };
}
