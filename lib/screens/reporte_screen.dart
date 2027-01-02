import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/profile_session_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/fila_venta.dart';
import '../models/factura.dart';
import '../models/invoice_status.dart';
import '../models/billing_customer.dart';
import '../models/customer_history.dart';
import '../models/payment_calendar_entry.dart';
import '../services/customer_terms_repository.dart';
import '../services/facturas_store.dart';
import '../services/payment_calendar_refresh.dart';
import '../services/payment_calendar_repository.dart';
import '../services/reporte_exporter.dart';
import '../services/reportes_store.dart';
import '../services/supabase_reportes_service.dart';
import '../services/vendedores_store.dart';
import '../theme/hg_theme.dart';
import '../widgets/invoice_cancellation_dialog.dart';
import '../widgets/payment_editor_dialog.dart';
import '../widgets/hg_alert_dialog.dart';
import '../widgets/hg_month_year_selector.dart';

import 'carga_facturas_screen.dart';
import 'cobros_mensuales_view.dart';
import 'catalogs/catalogs_screen.dart';
import 'clientes_screen.dart';
import 'customer_history_screen.dart';
import 'estadisticas_screen.dart';
import 'general_search_screen.dart';
import 'invoice_detail_dialog.dart';
import 'invoice_sequence_verification_dialog.dart';
import 'payment_calendar/payment_calendar_screen.dart';
import 'payment_calendar/dialogs/reschedule_reminder_dialog.dart';
import 'reporte/report_invoice_table.dart';
import 'reporte/report_filter_controls.dart';
import 'reporte/report_desktop_content.dart';
import 'reporte/report_desktop_filters.dart';
import 'reporte/report_header.dart';
import 'reporte/report_navigation_widgets.dart';
import 'reporte/report_mobile_list.dart';
import 'reporte/report_mobile_invoice_card.dart';
import 'reporte/report_mobile_scaffold.dart';
import 'reporte/report_filter_engine.dart';
import 'reporte/report_navigation_controller.dart';
import 'reporte/report_filters_controller.dart';
import 'reporte/report_sync_controller.dart';
import 'reporte/report_realtime_controller.dart';
import 'reporte/report_lifecycle_state.dart';
import 'reporte/report_period_controller.dart';
import 'reporte/report_invoice_controller.dart';
import 'reporte/report_payments_controller.dart';
import 'reporte/report_customer_controller.dart';
import 'reporte/report_additional_payments_dialog.dart';
import 'reporte/report_editable_invoice_row.dart';
import 'payment_reminders_screen.dart';
import 'updates_screen.dart';
import 'diagnostic_logs_screen.dart';
import 'offline_sync_center_screen.dart';

export 'reporte/report_navigation_controller.dart';
import 'reporte/report_responsive_layout.dart';
import 'reporte/report_summary_cards.dart';
import 'reporte/report_table_section.dart';
import 'vendedores_screen.dart';
import '../services/diagnostic_logger.dart';
import '../services/payment_receipt_png_service.dart';
import '../services/payment_completion.dart';
import '../services/offline_confirmed_cache.dart';
import '../services/offline_preparation_coordinator.dart';
import '../services/offline_production_preparation.dart';
import '../services/offline_session_context.dart';
import '../services/offline_sync_scheduler.dart';
import '../services/server_connectivity_service.dart';
import '../widgets/payment_receipt_prompt.dart';
import '../widgets/hg_menu_widgets.dart';

export 'reporte/report_responsive_layout.dart';

part 'reporte/reporte_screen_view.dart';

String _formatearFechaAbono(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

const reportSummaryLabels = <String>[
  'Total de ventas',
  'Total por cobrar',
  'Total de esmaltes',
  'Total de ventas mensuales',
  'Total de cobros mensuales',
  'Cartera mensual por cobrar',
];

enum ReportSummaryGroup { historical, monthly }

({Color foreground, Color background}) reportSummaryColors(
  HgThemeColors colors,
  ReportSummaryGroup group,
) =>
    switch (group) {
      ReportSummaryGroup.historical => (
          foreground: colors.warning,
          background: colors.warningContainer,
        ),
      ReportSummaryGroup.monthly => (
          foreground: colors.positive,
          background: colors.positiveContainer,
        ),
    };

const mobileReportNavigationLabels = <String>[
  'Ventas',
  'Búsqueda general',
  'Clientes',
  'Calendario'
];
const mobileReportNavigationDestinations = <NavigationDestination>[
  NavigationDestination(
    icon: Icon(Icons.receipt_long_outlined),
    label: 'Ventas',
  ),
  NavigationDestination(
    icon: Icon(Icons.manage_search_outlined),
    label: 'Búsqueda general',
  ),
  NavigationDestination(
    icon: Icon(Icons.groups_outlined),
    label: 'Clientes',
  ),
  NavigationDestination(
    icon: Icon(Icons.calendar_month_outlined),
    label: 'Calendario',
  ),
];
const mobileReportMenuSectionLabels = <String>[
  'Reportes mensuales',
  'Catálogos',
];

const logoReportMenuLabels = <String>[
  'Vendedores',
  'Estadísticas',
  'Logs y diagnóstico',
];

class ReportLogoMenu extends StatelessWidget {
  const ReportLogoMenu({
    required this.destination,
    required this.onSelected,
    this.onVerifyInvoices,
    this.compact = false,
    super.key,
  });

  final ReportDestination destination;
  final ValueChanged<ReportDestination> onSelected;
  final VoidCallback? onVerifyInvoices;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final logoSize = narrow ? 28.0 : (compact ? 32.0 : 34.0);
    final titleSize = narrow ? 12.0 : 14.0;
    final subtitleSize = narrow ? 7.0 : 8.0;

    return Semantics(
      button: true,
      label: 'Menú de Cosméticos HG',
      hint: 'Abre las opciones Vendedores y Estadísticas',
      child: HgActionMenuButton<ReportDestination>(
        key: const Key('report-logo-menu'),
        tooltip: 'Abrir menú de Cosméticos HG',
        constraints: const BoxConstraints(minWidth: 250, maxWidth: 280),
        onSelected: onSelected,
        itemBuilder: (_) => [
          HgMenuItem(
            value: ReportDestination.sellers,
            checked: destination == ReportDestination.sellers,
            icon: Icons.people_outline,
            label: 'Vendedores',
          ),
          if (onVerifyInvoices != null)
            HgMenuItem(
              onTap: onVerifyInvoices,
              icon: Icons.fact_check_outlined,
              label: 'Verificar facturas',
            ),
          const PopupMenuDivider(height: 10),
          HgMenuItem(
            value: ReportDestination.statistics,
            checked: destination == ReportDestination.statistics,
            icon: Icons.insights_outlined,
            label: 'Estadísticas',
          ),
          HgMenuItem(
            value: ReportDestination.diagnostics,
            checked: destination == ReportDestination.diagnostics,
            icon: Icons.bug_report_outlined,
            label: 'Logs y diagnóstico',
          ),
          HgMenuItem(
            value: ReportDestination.syncCenter,
            checked: destination == ReportDestination.syncCenter,
            icon: Icons.sync_outlined,
            label: 'Sincronización y almacenamiento',
          ),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image.asset(
                  'web/icons/Icon-192.png',
                  width: logoSize,
                  height: logoSize,
                  fit: BoxFit.cover,
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 10),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cosméticos HG',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: titleSize,
                      ),
                    ),
                    Text(
                      'P E R F E C T  N A I L S',
                      style: TextStyle(
                        color: const Color(0xFFF1E4C0),
                        fontSize: subtitleSize,
                        letterSpacing: narrow ? .35 : .5,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_drop_down,
                size: 18,
                color: Colors.white70,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReporteScreen extends StatefulWidget {
  const ReporteScreen({
    this.onCerrarSesion,
    this.onPerfilCambiar,
    this.onPerfilCerrar,
    this.onCambiarTema,
    this.modoOscuro = false,
    this.initialCalendarDate,
    this.calendarRequestId = 0,
    this.reportesService,
    this.vendedoresStore,
    this.customerFinder,
    super.key,
  });

  final VoidCallback? onCerrarSesion;
  final ProfileAction? onPerfilCambiar;
  final Future<void> Function()? onPerfilCerrar;
  final VoidCallback? onCambiarTema;
  final bool modoOscuro;
  final DateTime? initialCalendarDate;
  final int calendarRequestId;
  final SupabaseReportesService? reportesService;
  final VendedoresStore? vendedoresStore;
  final Future<BillingCustomer?> Function(String customerId)? customerFinder;

  @override
  State<ReporteScreen> createState() => _ReporteScreenState();
}

class _ReporteScreenState extends State<ReporteScreen>
    with WidgetsBindingObserver {
  static const _opcionAnul = 'ANULADA';
  final _facturas = FacturasStore.instance;
  final _exporter = ReporteExporter();
  late final VendedoresStore _vendedores;
  late final ReportesStore _reportes;
  late final ReportFiltersController _filtersController;
  static const _filterEngine = ReportFilterEngine();
  late final ReportNavigationController _navigationController;
  late final SupabaseReportesService _supabaseReportes;
  OfflinePreparationCoordinator? _offlinePreparation;
  OfflineSyncScheduler? _offlineScheduler;
  late final ReportSyncController _syncController;
  late final ReportRealtimeController _realtimeController;
  late final ReportPeriodController _periodController;
  late final ReportInvoiceController _invoiceController;
  late final ReportPaymentsController _paymentsController;
  late final ReportCustomerController _customerController;
  CustomerTermsDataSource? _customerTermsRepository;
  CustomerTermsDataSource get _profileCustomerTerms =>
      _customerTermsRepository ??= CustomerTermsRepository();
  late List<FilaVenta> _filas;
  ReportLifecycleState _lifecycleState = ReportLifecycleState.initializing;
  String? _activeReportId;
  int _handledCalendarRequestId = 0;
  final _busquedaController = TextEditingController();
  bool _openingInvoiceDetail = false;
  bool _mostrarResumen = true;
  int _versionCobrosMensuales = 0;
  final Set<String> _receiptPromptOperations = <String>{};
  List<MapEntry<int, FilaVenta>>? _visibleRowsForBuild;
  ReportAggregates get _historicalAggregates => _syncController.aggregates;
  bool get _actualizando => _syncController.refreshing;

  String get _filtro => _filtersController.query;
  set _filtro(String value) => _filtersController.setQuery(value);
  String get _filtroVendedor => _filtersController.seller;
  set _filtroVendedor(String value) => _filtersController.setSeller(value);
  String get _filtroEstado => _filtersController.status;
  set _filtroEstado(String value) => _filtersController.setStatus(value);
  String get _filtroPlazo => _filtersController.paymentTerm;
  set _filtroPlazo(String value) => _filtersController.setPaymentTerm(value);
  Map<String, String> get _filtrosColumnas => _filtersController.columnFilters;

  ReportDestination get _destination => _navigationController.destination;

  bool get _vistaCobrosMensuales =>
      _destination == ReportDestination.monthlyCollections;
  bool get _vistaEstadisticas => _destination == ReportDestination.statistics;
  bool get _vistaVendedores => _destination == ReportDestination.sellers;
  bool get _vistaClientes => _destination == ReportDestination.clients;
  bool get _vistaCalendario => _destination == ReportDestination.calendar;
  bool get _vistaCargaFacturas =>
      _destination == ReportDestination.invoiceImport;
  bool get _vistaBusquedaGeneral =>
      _destination == ReportDestination.globalSearch;
  bool get _vistaCatalogos => _destination == ReportDestination.catalogs;
  bool get _vistaDiagnostico => _destination == ReportDestination.diagnostics;
  bool get _vistaCentroSincronizacion =>
      _destination == ReportDestination.syncCenter;
  bool get _esAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void _navigate(ReportDestination destination) =>
      _navigationController.navigate(destination);

  void _goBack() => _navigationController.goBack();

  void _onNavigationChanged() {
    if (mounted) setState(() {});
  }

  void _onSyncChanged() {
    if (mounted) setState(() {});
  }

  ReportResponsiveLayout get _reportLayout =>
      ReportResponsiveLayout.forWidth(MediaQuery.sizeOf(context).width);

  double get _escalaReporte => _reportLayout.tableScale;

  @override
  void initState() {
    super.initState();
    _filtersController = ReportFiltersController();
    _navigationController = ReportNavigationController();
    _navigationController.addListener(_onNavigationChanged);
    final user = Supabase.instance.client.auth.currentUser;
    final offlineProfile = OfflineSessionContext.instance.profile;
    final metadata = {...?user?.appMetadata, ...?user?.userMetadata};
    final projectId =
        Uri.tryParse(Supabase.instance.client.rest.url)?.host ?? 'unknown';
    final organizationId = metadata['organization_id']?.toString() ??
        offlineProfile?.organizationId ??
        '';
    final userId = user?.id ?? offlineProfile?.uid ?? '';
    _reportes = ReportesStore(
      cacheScope: OfflineCacheScope(
        projectId: projectId,
        userId: userId,
        organizationId: organizationId,
      ),
    );
    _vendedores = widget.vendedoresStore ??
        VendedoresStore(organizationId: offlineProfile?.organizationId);
    _supabaseReportes = widget.reportesService ?? SupabaseReportesService();
    final offlineScope = _reportes.offlineScope;
    if (offlineScope?.isValid == true) {
      _offlinePreparation = OfflineProductionPreparation(
        client: Supabase.instance.client,
        scope: offlineScope!,
      ).createCoordinator();
    }
    _syncController = ReportSyncController(
      service: SupabaseReportSyncService(_supabaseReportes),
      reports: ReportesStoreSyncAdapter(_reportes),
      vendors: VendedoresSyncAdapter(_vendedores),
      loadCachedReports: _reportes.cargarDesdeCache,
      allowOfflineFirst: OfflineSessionContext.instance.active,
    );
    _realtimeController = ReportRealtimeController(
      service: SupabaseReportRealtimeService(_supabaseReportes),
      onRows: _onRealtimeRows,
      onError: _onRealtimeError,
    );
    _periodController = ReportPeriodController(
      store: ReportesStorePeriodAdapter(_reportes),
      service: SupabaseReportPeriodService(_supabaseReportes),
    );
    _invoiceController = ReportInvoiceController(
      invoices: _facturas,
      sellers: VendedoresStoreInvoiceAdapter(_vendedores),
      service: SupabaseReportInvoiceService(_supabaseReportes),
    );
    _paymentsController = ReportPaymentsController(
      service: SupabaseReportPaymentsService(_supabaseReportes),
      onPersisted: () async => paymentCalendarRefresh.refresh(),
    );
    _offlineScheduler = OfflineSyncScheduler(
      connectivity: ServerConnectivityService(),
      sync: _paymentsController.syncOffline,
    )..start();
    unawaited(_paymentsController.syncOffline());
    _customerController = ReportCustomerController(
      lookup: CustomerTermsLookupAdapter(
        widget.customerFinder ??
            (customerId) => CustomerTermsRepository().findCustomerById(
                  customerId,
                ),
      ),
      repository: _profileCustomerTerms,
      onChanged: () async => paymentCalendarRefresh.refresh(),
    );
    _syncController.addListener(_onSyncChanged);
    WidgetsBinding.instance.addObserver(this);
    _crearFilas();
    _inicializar();
    _applyCalendarRequest();
  }

  @override
  void didUpdateWidget(covariant ReporteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.calendarRequestId != widget.calendarRequestId) {
      _applyCalendarRequest();
    }
  }

  void _applyCalendarRequest() {
    if (widget.initialCalendarDate == null ||
        widget.calendarRequestId == _handledCalendarRequestId) {
      return;
    }
    _handledCalendarRequestId = widget.calendarRequestId;
    _navigationController.replace(ReportDestination.calendar);
  }

  @override
  void dispose() {
    _lifecycleState = ReportLifecycleState.recoverableError;
    WidgetsBinding.instance.removeObserver(this);
    _filtersController.dispose();
    _syncController.removeListener(_onSyncChanged);
    _syncController.dispose();
    _navigationController.removeListener(_onNavigationChanged);
    _navigationController.dispose();
    _realtimeController.dispose();
    _offlineScheduler?.dispose();
    _periodController.dispose();
    _busquedaController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final enPrimerPlano = state == AppLifecycleState.resumed;
    if (!enPrimerPlano) {
      unawaited(_realtimeController.pause());
      _offlineScheduler?.stop();
      return;
    }
    _offlineScheduler?.triggerNow();
    unawaited(_paymentsController.syncOffline());
    unawaited(_actualizarConsumidoresDeAbonos());
    final target = _realtimeTarget;
    if (target != null) unawaited(_realtimeController.resume(target));
  }

  void _abrirRecordatorios() => _navigate(ReportDestination.calendar);

  Future<void> _verificarFacturas() async {
    await showDialog<void>(
      context: context,
      builder: (_) => InvoiceSequenceVerificationDialog(
        loader: _supabaseReportes.verificarSecuenciaFacturas,
        onOpenReport: _abrirReferenciaEnReporte,
      ),
    );
  }

  void _abrirReferenciaEnReporte(String reference) {
    Navigator.of(context).pop();
    _filtersController.setQuery(reference);
    _navigate(ReportDestination.sales);
    if (mounted) setState(() {});
  }

  void _mostrarReporteVentas() => _navigate(ReportDestination.sales);

  void _mostrarClientes() => _navigate(ReportDestination.clients);

  Future<void> _inicializar() async {
    await _limpiarPreferenciasTablaAntiguas();
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(
          () => _mostrarResumen = prefs.getBool('report_show_summary') ?? true);
    }
    final loaded = await _syncController.loadInitial();
    if (!mounted) return;
    if (!loaded) {
      final error = _syncController.error;
      _lifecycleState = error is JwtSessionLoadException
          ? ReportLifecycleState.noSession
          : ReportLifecycleState.recoverableError;
      _mostrarErrorNube(error is JwtSessionLoadException
          ? error.toString()
          : 'No se pudieron cargar los reportes: $error');
    } else {
      _lifecycleState = _syncController.hasConfirmedReports
          ? ReportLifecycleState.ready
          : ReportLifecycleState.noReports;
      if (_syncController.hasConfirmedReports) {
        _activarReporte(_reportes.activo, guardar: false);
      }
      setState(() {});
    }
  }

  Future<void> _setMostrarResumen(bool value) async {
    setState(() => _mostrarResumen = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('report_show_summary', value);
  }

  Future<void> _limpiarPreferenciasTablaAntiguas() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final legacyKeys = preferences.getKeys().where(
            (key) =>
                key.startsWith('report_filters_v2:') ||
                key.startsWith('report_filters:') ||
                key.startsWith('report_table:') ||
                key.startsWith('report_invoice_snapshot:'),
          );
      for (final key in legacyKeys) {
        await preferences.remove(key);
      }
    } catch (_) {
      // Cleanup is best effort and must never prevent loading remote data.
    }
  }

  void _actualizarFiltros(VoidCallback change) {
    setState(change);
  }

  void _limpiarFiltros() {
    _filtersController.clear();
    if (mounted) {
      _busquedaController.clear();
      setState(() {});
    }
  }

  Future<void> _cargarReportes() async {
    final loaded = await _syncController.reload();
    if (!loaded) {
      if (mounted) _lifecycleState = ReportLifecycleState.recoverableError;
      _mostrarErrorNube(
          'No se pudieron cargar los reportes: ${_syncController.error}');
      return;
    }
    if (mounted && _syncController.hasConfirmedReports) {
      _lifecycleState = ReportLifecycleState.ready;
      _activarReporte(_reportes.activo, guardar: false);
    }
  }

  Future<void> _actualizarDesdeSupabase() async {
    if (_actualizando) return;
    try {
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession == null) {
        throw const AuthException('La sesión ya no está activa.');
      }
      await auth.refreshSession();
      await _cargarReportes();
      if (!mounted) return;
      if (_vistaCobrosMensuales) {
        setState(() => _versionCobrosMensuales++);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sesión y datos actualizados correctamente.'),
        ),
      );
    } catch (error) {
      _mostrarErrorNube('No se pudo actualizar: $error');
    }
  }

  Future<void> _sincronizarTodoOffline() async {
    final preparation = _offlinePreparation;
    if (preparation != null) {
      // Existing entities are reconciled through the same confirmed adapters;
      // pending financial operations remain exclusively in the outbox.
      await preparation.prepare(resume: false);
    }
    await _actualizarDesdeSupabase();
  }

  Future<void> _actualizarConsumidoresDeAbonos() async {
    final updated = await _syncController.refreshAggregates();
    if (!updated) return;
    if (!mounted) return;
    setState(() {
      _versionCobrosMensuales++;
    });
  }

  Future<void> _ofrecerComprobante(FilaVenta invoice) async {
    if (!mounted || invoice.anulada || invoice.pendienteVerificacion) return;
    final user = Supabase.instance.client.auth.currentUser;
    final organization = user?.userMetadata?['organization_id']?.toString() ??
        user?.appMetadata['organization_id']?.toString() ??
        'organization-unresolved';
    final operation = '$organization|${paymentOperationKey(invoice)}';
    if (!_receiptPromptOperations.add(operation)) return;
    await showPaymentReceiptPrompt(context, invoice);
  }

  void _activarReporte(ReporteMensual reporte, {bool guardar = true}) {
    unawaited(_periodController.activate(reporte, persist: false));
    final reportChanged = _activeReportId != reporte.id;
    _activeReportId = reporte.id;
    // Keep confirmed rows while a same-report refresh/reconnect is pending.
    // A different report must start with its own data only.
    if (reportChanged) {
      reporte.filas = [];
      reporte.facturas = [];
      _filas = const [];
    }
    _normalizarVendedores();
    _normalizarFilas();
    _facturas
      ..mesPermitido = reporte.mes
      ..anioPermitido = reporte.anio
      ..cargar(reporte.facturas);
    if (mounted) setState(() {});
    _escucharReporteActivo();
    if (guardar) unawaited(_guardarProgreso());
  }

  void _escucharReporteActivo() {
    unawaited(_recuperarYEscucharReporteActivo());
  }

  ReportRealtimeTarget? get _realtimeTarget {
    if ((_lifecycleState != ReportLifecycleState.ready &&
            _lifecycleState != ReportLifecycleState.recoverableError) ||
        _reportes.reportes.isEmpty ||
        _activeReportId == null) {
      return null;
    }
    return ReportRealtimeTarget(
      id: _reportes.activo.id,
      name: _reportes.activo.nombre,
    );
  }

  Future<void> _recuperarYEscucharReporteActivo() async {
    final target = _realtimeTarget;
    if (target == null) return;
    await _realtimeController.reconnect(target);
    if (_realtimeController.lastRows == null) {
      final scope = _reportes.cacheScope;
      if (scope != null && scope.isValid) {
        final cached = await OfflineConfirmedCache.instance.read(
          entity: 'report_rows:${target.id}',
          scope: scope,
        );
        if (cached != null && cached.items.isNotEmpty && mounted) {
          _onRealtimeRows(cached.items);
        }
      }
    }
  }

  void _onRealtimeRows(List<Map<String, dynamic>> datos) {
    final scope = _reportes.cacheScope;
    final reportId = _reportes.activo.id;
    if (scope != null && scope.isValid) {
      unawaited(OfflineConfirmedCache.instance.replace(
        entity: 'report_rows:$reportId',
        scope: scope,
        items: datos,
        complete: true,
      ));
    }
    _aplicarFilasRealtime(datos, _reportes.activo);
  }

  void _onRealtimeError(Object error) {
    unawaited(DiagnosticLogger.instance
        .error('Realtime', 'Error de suscripción', error: error));
    _mostrarErrorRealtime(error);
  }

  void _aplicarFilasRealtime(
    List<Map<String, dynamic>> datos,
    ReporteMensual reporte,
  ) {
    if (!mounted || _reportes.activo.id != reporte.id) return;
    final porNumero = <int, FilaVenta>{};
    for (final dato in datos) {
      final numero = (dato['nro_fila'] as num?)?.toInt();
      if (numero == null) continue;
      final fila = FilaVenta(numero: numero);
      porNumero[numero] = fila;
      final referenciaNube = dato['ref_fact']?.toString().trim() ?? '';
      final rawSeller = dato['vendedor']?.toString() ?? '';
      fila
        ..vendedor = canonicalSellerCode(rawSeller, _vendedores.vendedores) ??
            vendedorPersistible(rawSeller)
        ..esmalte = (dato['esmaltes'] as num?)?.toInt() ?? 0;
      // Legacy rows can have an empty ref_fact even though the locally
      // imported report still has the reference (most visibly, row 1).
      // Do not erase that valid value while synchronizing.
      if (referenciaNube.isNotEmpty) fila.referencia = referenciaNube;
      final abonos = dato['abonos'];
      if (abonos is List) {
        final comentarios = dato['comentarios_abonos'];
        final numerosRecibo = dato['numeros_recibo'];
        final fechas = dato['fechas_abonos'];
        final metodos = dato['metodos_pago_abonos'];
        final numerosCheque = dato['numeros_cheque_abonos'];
        final bancos = dato['bancos_emisores_abonos'];
        final fechasCheque = dato['fechas_cheque_abonos'];
        fila.abonos
          ..clear()
          ..addAll(
            List.generate(abonos.length, (indice) {
              final comentario =
                  comentarios is List && indice < comentarios.length
                      ? comentarios[indice]?.toString() ?? ''
                      : '';
              final recibo = numerosRecibo is List &&
                      indice < numerosRecibo.length &&
                      numerosRecibo[indice] != null
                  ? int.tryParse(numerosRecibo[indice].toString())
                  : null;
              return Abono(
                valor: (abonos[indice] as num?)?.toDouble() ?? 0,
                numeroRecibo: recibo,
                comentario: comentario,
                metodoPago: metodos is List &&
                        indice < metodos.length &&
                        metodosPagoPermitidos
                            .contains(metodos[indice]?.toString())
                    ? metodos[indice].toString()
                    : null,
                numeroCheque: metodos is List &&
                        indice < metodos.length &&
                        metodos[indice]?.toString() == 'cheque' &&
                        numerosCheque is List &&
                        indice < numerosCheque.length
                    ? numerosCheque[indice]?.toString().trim()
                    : null,
                bancoEmisorCheque: metodos is List &&
                        indice < metodos.length &&
                        metodos[indice]?.toString() == 'cheque' &&
                        bancos is List &&
                        indice < bancos.length
                    ? bancos[indice]?.toString()
                    : null,
                fechaCheque: fechasCheque is List &&
                        indice < fechasCheque.length &&
                        fechasCheque[indice] != null
                    ? DateTime.tryParse(fechasCheque[indice].toString())
                    : null,
                fecha: fechas is List &&
                        indice < fechas.length &&
                        fechas[indice] != null
                    ? DateTime.tryParse(fechas[indice].toString())
                    : null,
              );
            }),
          );
        while (fila.abonos.length < 2) {
          fila.abonos.add(Abono());
        }
      }
      if (fila.referencia.isNotEmpty) {
        _completarFacturaNube(fila, fila.referencia);
      }
    }
    _filas = porNumero.values.toList()
      ..sort((a, b) => a.numero.compareTo(b.numero));
    _normalizarFilas();
    setState(() {});
    unawaited(_actualizarConsumidoresDeAbonos());
  }

  void _mostrarErrorRealtime(Object error) {
    if (!mounted || !_realtimeController.foreground) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'No se pudo sincronizar el reporte en tiempo real: $error',
        ),
        backgroundColor: context.hg.danger,
        action: SnackBarAction(
          label: 'Reintentar',
          textColor: Colors.white,
          onPressed: () => unawaited(_recuperarYEscucharReporteActivo()),
        ),
      ),
    );
  }

  Future<void> _guardarProgreso() async {
    if (_reportes.reportes.isEmpty) return;
    await _periodController.persistActive();
  }

  Future<void> _nuevoReporte() async {
    final siguiente = DateTime(_reportes.activo.anio, _reportes.activo.mes + 1);

    var mes = siguiente.month;
    final anioController = TextEditingController(text: '${siguiente.year}');

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, actualizar) => HgAlertDialog(
          title: const Text('Crear nuevo reporte'),
          content: SizedBox(
            width: 340,
            child: Row(
              children: [
                Expanded(
                  child: HgSelectField<int>(
                    initialValue: mes,
                    decoration: const InputDecoration(
                      labelText: 'Mes',
                      border: OutlineInputBorder(),
                    ),
                    items: List.generate(
                      12,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text(_nombreMes(i + 1)),
                      ),
                    ),
                    onChanged: (valor) => actualizar(() => mes = valor ?? mes),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: anioController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Año',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );

    final anio = int.tryParse(anioController.text);
    anioController.dispose();

    if (confirmar != true || !mounted) return;

    if (anio == null || anio < 2020 || anio > 2100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un año entre 2020 y 2100.')),
      );
      return;
    }

    if (_reportes.reportes.any(
      (reporte) => reporte.anio == anio && reporte.mes == mes,
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ese reporte mensual ya existe. Selecciónalo en la lista.',
          ),
        ),
      );
      return;
    }

    try {
      await _periodController.create(anio, mes);

      if (!mounted) return;

      _activarReporte(_reportes.activo);
    } catch (error) {
      _mostrarErrorNube('No se pudo crear el reporte: $error');
    }
  }

  String _nombreMes(int mes) => const [
        'Enero',
        'Febrero',
        'Marzo',
        'Abril',
        'Mayo',
        'Junio',
        'Julio',
        'Agosto',
        'Septiembre',
        'Octubre',
        'Noviembre',
        'Diciembre',
      ][mes - 1];

  void _crearFilas() {
    _filas = [FilaVenta(numero: 1)];
  }

  Future<void> _completarFacturaNube(FilaVenta fila, String referencia) async {
    if (fila.cliente.isNotEmpty && fila.venta > 0) return;
    try {
      final changed = await _invoiceController.completeFromCanonical(
        fila,
        referencia,
      );
      if (!mounted || !changed) return;
      setState(() {});
    } catch (_) {
      // El stream volverá a intentar completar la factura en la próxima emisión.
    }
  }

  Future<bool> _guardarFilaNube(FilaVenta fila) async {
    if (!fila.tieneDatos) return true;
    try {
      return _invoiceController.saveRow(fila, _reportes.activo.nombre);
    } catch (error) {
      _mostrarErrorNube('No se pudo guardar la fila ${fila.numero}: $error');
      return false;
    }
  }

  void _mostrarErrorNube(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje), backgroundColor: context.hg.danger),
    );
  }

  void _normalizarFilas() {
    _filas = _invoiceController.normalizeRows(_filas);
  }

  Future<FilaVenta?> _resolverFilaCanonica(
    FilaVenta fila, {
    String? mesReporte,
  }) {
    return _supabaseReportes.obtenerFilaCanonica(
      fila,
      mesReporte ?? _reportes.activo.nombre,
    );
  }

  void _normalizarVendedores() {
    for (final fila in _filas) {
      final raw = fila.vendedor.trim();
      if (raw.isEmpty) continue;
      fila.vendedor = canonicalSellerCode(raw, _vendedores.vendedores) ??
          vendedorPersistible(raw);
    }
  }

  void _asegurarFilaVacia() {
    _normalizarFilas();
  }

  Future<void> _actualizarVendedor(FilaVenta fila, String vendedor) async {
    final canonica = await _resolverFilaCanonica(fila);
    if (canonica == null) {
      _mostrarErrorNube(
          'La factura ya no está disponible. Actualiza e inténtalo nuevamente.');
      return;
    }
    fila = canonica;
    if (!mounted) return;
    if (vendedor.trim().toUpperCase() == _opcionAnul) {
      if (fila.anulada) return;
      final cancellation = await showInvoiceCancellationDialog(
        context,
        reference: fila.referencia,
      );
      if (!mounted) return;
      if (cancellation?.status != InvoiceOperationalStatus.cancelled) return;
      final anulada = await _invoiceController.cancelSeller(
          _filas, fila, cancellation!, _reportes.activo.nombre);
      if (!mounted) return;
      if (!anulada) {
        _mostrarErrorNube('No se pudo anular la factura.');
        return;
      }
      await _cargarReportes();
      await _actualizarConsumidoresDeAbonos();
      return;
    }
    final canonical = canonicalSellerCode(vendedor, _vendedores.vendedores);
    if (fila.anulada && canonical != null) {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => HgAlertDialog(
          title: const Text('Reactivar factura'),
          content: const Text(
            '¿Reactivar factura? Sus valores volverán a incluirse en los reportes',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const ValueKey('confirm-reactivate-invoice'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reactivar factura'),
            ),
          ],
        ),
      );
      if (confirmar != true || !mounted) return;
      final reactivada = await _invoiceController.reactivateSeller(
        _filas,
        fila,
        canonical,
        _reportes.activo.nombre,
      );
      if (!mounted) return;
      if (!reactivada) {
        _mostrarErrorNube('No se pudo reactivar la factura.');
        return;
      }
      // Reload the joined operational status, aggregates, filters and
      // consumers in one complete snapshot; Realtime remains subscribed.
      await _cargarReportes();
      await _actualizarConsumidoresDeAbonos();
      return;
    }
    final guardado = await _invoiceController.updateSeller(
      _filas,
      fila,
      vendedor,
      _reportes.activo.nombre,
    );
    if (!mounted) return;
    if (guardado) {
      await _cargarReportes();
    } else {
      _mostrarErrorNube('No se pudo guardar el vendedor.');
    }
  }

  Future<void> _actualizarEsmalte(FilaVenta fila, int esmalte) async {
    final canonica = await _resolverFilaCanonica(fila);
    if (canonica == null) {
      _mostrarErrorNube(
          'La factura ya no está disponible. Actualiza e inténtalo nuevamente.');
      return;
    }
    fila = canonica;
    final guardado = await _invoiceController.updateNailPolish(
      _filas,
      fila,
      esmalte,
      _reportes.activo.nombre,
    );
    if (!mounted) return;
    if (guardado) {
      await _cargarReportes();
    } else {
      _mostrarErrorNube('No se pudo guardar el esmalte.');
    }
  }

  Future<bool> _editarAbono(
    FilaVenta fila,
    int indice, {
    bool nuevo = false,
    Abono? borrador,
    String? mesReporte,
    bool pagoCompletoInicial = false,
  }) async {
    final canonica = await _resolverFilaCanonica(
      fila,
      mesReporte: mesReporte,
    );
    if (canonica == null) {
      _mostrarErrorNube(
          'La factura ya no está disponible. Actualiza e inténtalo nuevamente.');
      return false;
    }
    fila = canonica;
    if (!mounted) return false;
    final esNuevoAbono = nuevo ||
        (indice >= 0 &&
            indice < fila.abonos.length &&
            !esAbonoCanonico(fila.abonos[indice]));
    if (fila.anulada ||
        (esNuevoAbono && fila.pagada) ||
        (esNuevoAbono && fila.saldo <= .005)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Esta factura está pagada, anulada o no tiene saldo pendiente.'),
        ));
      }
      return false;
    }
    final abono = borrador ?? (nuevo ? Abono() : fila.abonos[indice]);
    // Empty Abono 1/2 controls follow the new-payment date rule. A real
    // historical payment with a null date remains null.
    final saldoInicial = fila.saldo + (nuevo ? 0 : abono.valor);
    final factura = fila.numeroFactura.trim().isEmpty
        ? fila.referencia
        : fila.numeroFactura;
    final resultado = await showPaymentEditorDialog(
      context: context,
      title: 'Abono ${indice + 1}',
      initialPayment: abono,
      availableBalance: saldoInicial,
      initialFullPayment: pagoCompletoInicial && esNuevoAbono,
      fullPaymentEnabled: !fila.pagada,
      allowDelete: !nuevo,
      invoiceLabel: factura,
      deleteSemanticLabel: 'Eliminar abono ${indice + 1}',
      defaultDateToToday: esNuevoAbono,
    );
    if (!mounted) return false;
    if (resultado?.action == PaymentEditorAction.delete) {
      final saldoActual = fila.saldo;
      final saldoResultante = saldoActual + abono.valor;
      final confirmado = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => HgAlertDialog(
          title: const Text('Eliminar este abono'),
          content: Text(
            '¿Eliminar este abono? Esta acción modificará el total pagado y el saldo pendiente.\n\n'
            'Saldo actual: \$${saldoActual.toStringAsFixed(2)}\n'
            'Saldo resultante: \$${saldoResultante.toStringAsFixed(2)}'
            '${fila.pagada ? '\n\nLa factura volverá a tener saldo pendiente y se eliminará su fecha de cancelación.' : ''}',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar')),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error),
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Eliminar abono'),
            ),
          ],
        ),
      );
      if (confirmado != true || !mounted) return false;
      await _eliminarAbono(fila, indice, mesReporte: mesReporte);
      return true;
    }
    final pagoResultado = resultado?.payment;
    if (pagoResultado == null) return false;
    if (!esNuevoAbono) {
      final confirmado = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => HgAlertDialog(
          title: const Text('Confirmar cambios del abono'),
          content: Text(
            'Valor: \$${abono.valor.toStringAsFixed(2)} → \$${pagoResultado.valor.toStringAsFixed(2)}\n'
            'Fecha: ${pagoResultado.fecha == null ? 'No disponible' : _formatearFechaAbono(pagoResultado.fecha!)}\n'
            'Recibo: ${pagoResultado.numeroRecibo?.toString() ?? 'Sin recibo'}\n'
            'Comentario: ${pagoResultado.comentario.trim().isEmpty ? 'Sin comentario' : pagoResultado.comentario.trim()}',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Confirmar cambios')),
          ],
        ),
      );
      if (confirmado != true || !mounted) return false;
    }
    final reportName = mesReporte ?? _reportes.activo.nombre;
    final resultadoPago = await _paymentsController.save(
      row: fila,
      reportName: reportName,
      index: indice,
      payment: pagoResultado,
      isNew: esNuevoAbono,
      fullPayment: pagoCompletoInicial && esNuevoAbono,
    );
    if (!resultadoPago.succeeded) {
      if (!mounted) return false;
      if (resultadoPago.status == ReportPaymentStatus.conflict) {
        _aplicarSnapshotCanonico(fila, resultadoPago.refreshedRow);
        await _cargarReportes();
        if (!mounted) return false;
        _mostrarErrorNube(
          'El abono cambió en otro dispositivo. Los datos fueron actualizados; revisa y confirma nuevamente.',
        );
        return false;
      }
      final mensaje = resultadoPago.message ?? '';
      if (resultadoPago.status == ReportPaymentStatus.pendingOffline) {
        _mostrarErrorNube(
          mensaje.isEmpty
              ? 'Abono pendiente de sincronización. No se emitirá comprobante hasta confirmarlo.'
              : mensaje,
        );
        return false;
      }
      if (resultadoPago.status == ReportPaymentStatus.rejected &&
          mensaje.contains('Sobrepago')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: context.hg.warning,
            content: Text(
              'El total de abonos supera el valor de la factura '
              '(\$${fila.venta.toStringAsFixed(2)}).',
            ),
          ),
        );
      } else {
        _mostrarErrorNube(
          resultadoPago.status == ReportPaymentStatus.rejected
              ? 'Una factura anulada no puede recibir abonos.'
              : resultadoPago.status == ReportPaymentStatus.invalid
                  ? 'El método de pago no es válido. Selecciona transferencia, efectivo o cheque.'
                  : 'No fue posible guardar el abono. Inténtalo nuevamente.',
        );
      }
      return false;
    }
    if (!mounted) return false;
    setState(() {
      if (mesReporte == null) _asegurarFilaVacia();
    });
    try {
      await _cargarReportes();
    } catch (_) {
      // The canonical payment was confirmed; a list refresh is best effort.
    }
    await _actualizarConsumidoresDeAbonos();
    if (mesReporte != null && mounted) {
      setState(() => _versionCobrosMensuales++);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Abono guardado correctamente')),
      );
    }
    if (resultadoPago.shouldOfferReceipt && mounted) {
      await _ofrecerComprobante(resultadoPago.completedInvoice!);
    }
    return true;
  }

  Future<void> _abrirDetalleFactura(
    FilaVenta fila, {
    String? mesReporte,
    bool desdePerfilCliente = false,
  }) async {
    if (_openingInvoiceDetail) return;
    _openingInvoiceDetail = true;
    final canonica = await _resolverFilaCanonica(
      fila,
      mesReporte: mesReporte,
    );
    if (canonica == null) {
      _openingInvoiceDetail = false;
      _mostrarErrorNube(
          'La factura ya no está disponible. Actualiza e inténtalo nuevamente.');
      return;
    }
    fila = canonica;
    DateTime? scheduledDate;
    try {
      scheduledDate =
          await _supabaseReportes.obtenerFechaCobro(fila.referencia);
    } catch (_) {}
    if (!mounted) {
      _openingInvoiceDetail = false;
      return;
    }
    try {
      await showInvoiceDetailDialog(
        context,
        invoice: fila,
        scheduledDate: scheduledDate,
        reportMonth: mesReporte ?? _reportes.activo.nombre,
        onPayment: () async {
          await _editarAbono(
            fila,
            fila.abonos.length,
            nuevo: true,
            mesReporte: mesReporte,
          );
        },
        onEditPayment: (index) async {
          await _editarAbono(
            fila,
            index,
            mesReporte: mesReporte,
          );
        },
        onPayInFull: () async {
          await _editarAbono(
            fila,
            fila.abonos.length,
            nuevo: true,
            mesReporte: mesReporte,
            pagoCompletoInicial: true,
          );
        },
        onReschedule: () => _reprogramarDesdeDetalle(fila),
        onViewCustomerProfile:
            desdePerfilCliente ? null : () => _openCustomerProfile(fila),
        onShareReceipt: (invoice) =>
            PaymentReceiptPngService().share(invoice, context),
        onSharePaymentReceipt: (invoice, paymentIndex) =>
            showPaymentReceiptPrompt(
          context,
          invoice,
          paymentIndex: paymentIndex,
        ),
        onClosed: () async {
          if (mesReporte != null) await _cargarReportes();
          paymentCalendarRefresh.refresh();
          if (mounted) setState(() {});
        },
      );
    } finally {
      _openingInvoiceDetail = false;
    }
  }

  Future<void> _abrirDetalleDesdePerfil(
    CustomerHistoryInvoice invoice,
    BillingCustomer customer,
  ) async {
    List<GlobalInvoiceRow> matches;
    try {
      matches = await _supabaseReportes.buscarFilasGlobales(
        invoice.reference,
        offset: 0,
        limit: 50,
      );
    } catch (_) {
      if (mounted) {
        _mostrarErrorNube('No se pudo cargar el detalle de la factura.');
      }
      return;
    }
    if (!mounted) return;
    final exact = matches.where(
      (item) =>
          item.row.referencia.trim() == invoice.reference.trim() &&
          item.reportMonth == invoice.reportMonth,
    );
    final fallback = matches.where(
      (item) => item.row.referencia.trim() == invoice.reference.trim(),
    );
    final match = exact.firstOrNull ?? fallback.firstOrNull;
    if (match == null) {
      _mostrarErrorNube('No se encontró la fila original de esta factura.');
      return;
    }
    if (match.row.cliente.trim().isEmpty) {
      match.row.cliente = customer.name;
    }
    if (match.row.nombreComercial.trim().isEmpty) {
      match.row.nombreComercial = customer.commercialName;
    }
    await _abrirDetalleFactura(
      match.row,
      mesReporte: match.reportMonth,
      desdePerfilCliente: true,
    );
  }

  Future<bool> _openCustomerProfile(FilaVenta invoice) async {
    final customerId = invoice.customerId?.trim() ?? '';
    if (customerId.isEmpty) return false;
    final customer = await _customerController.resolve(customerId);
    if (!mounted || customer == null) return false;
    await showDialog<void>(
      context: context,
      builder: (_) => CustomerHistoryScreen(
        customer: customer,
        onToggleTheme: widget.onCambiarTema,
        onEditTerm: _editProfileCustomerTerm,
        onEditHours: (customer, value) async {
          final updated = await _customerController.saveHours(customer, value);
          if (updated == null) {
            throw StateError('No se pudo actualizar el horario.');
          }
          return updated;
        },
        onSchedule: _scheduleProfileCustomer,
        onDelete: _deleteProfileCustomer,
        onOpenInvoiceDetail: _abrirDetalleDesdePerfil,
      ),
    );
    if (!mounted) return true;
    return true;
  }

  Future<int?> _editProfileCustomerTerm(BillingCustomer customer) async {
    final input = TextEditingController(
      text: customer.paymentTermDays?.toString() ?? '',
    );
    final days = await showDialog<int>(
      context: context,
      builder: (dialogContext) => HgAlertDialog(
        title: const Text('Plazo habitual de pago'),
        content: TextField(
          controller: input,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Días'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              int.tryParse(input.text.trim()),
            ),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    input.dispose();
    if (days == null || days < 0 || !mounted) return null;
    final impacted = await _profileCustomerTerms.previewImpact(
      customer.id,
      days,
    );
    if (!mounted) return null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => HgAlertDialog(
        title: const Text('Confirmar plazo'),
        content: Text(
          impacted == 0
              ? 'Se guardará el plazo habitual del cliente.'
              : 'Se actualizarán $impacted facturas existentes con el nuevo plazo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return null;
    return _customerController.saveTerm(
      customer,
      days,
      applyExisting: true,
    );
  }

  Future<void> _scheduleProfileCustomer(BillingCustomer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => HgAlertDialog(
        title: const Text('Programar facturas pendientes'),
        content: Text(
          'Se programarán las facturas elegibles de ${customer.name} sin modificar recordatorios existentes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Programar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _customerController.schedulePending(customer);
  }

  Future<bool> _deleteProfileCustomer(BillingCustomer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => HgAlertDialog(
        title: const Text('Eliminar cliente'),
        content: const Text(
          'Se quitará al cliente del apartado Clientes. Sus facturas, abonos y recordatorios se conservarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar cliente'),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    return _customerController.delete(customer);
  }

  Future<void> _reprogramarDesdeDetalle(FilaVenta fila) async {
    final repository = PaymentCalendarRepository();
    try {
      final matches =
          await repository.searchSchedulableInvoices(fila.referencia);
      SchedulableInvoice? invoice;
      for (final item in matches) {
        if (item.facturaId == fila.referencia.trim()) {
          invoice = item;
          break;
        }
      }
      if (invoice == null) {
        _mostrarErrorNube(
          'La factura no está pendiente o no tiene cliente y plazo configurados.',
        );
        return;
      }
      if (!mounted) return;
      final entry = PaymentCalendarEntry(
        reminderId: '',
        facturaId: invoice.facturaId,
        invoiceNumber: invoice.invoiceNumber,
        cliente: invoice.cliente,
        nombreComercial: invoice.nombreComercial,
        invoiceDate: invoice.invoiceDate,
        reminderDate: invoice.reminderDate ?? invoice.invoiceDate,
        balance: invoice.balance,
      );
      final edit = await showRescheduleReminderDialog(context, entry);
      if (edit == null || !mounted) return;
      await repository.scheduleInvoice(
        facturaId: fila.referencia,
        date: edit.date,
        comment: edit.comment,
      );
      paymentCalendarRefresh.refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Factura reprogramada correctamente.')),
      );
    } catch (_) {
      _mostrarErrorNube(
        'No fue posible reprogramar la factura. Actualiza e inténtalo nuevamente.',
      );
    }
  }

  Future<void> _eliminarAbono(
    FilaVenta fila,
    int indice, {
    String? mesReporte,
  }) async {
    final canonica = await _resolverFilaCanonica(
      fila,
      mesReporte: mesReporte,
    );
    if (canonica == null) {
      _mostrarErrorNube(
          'La factura ya no está disponible. Actualiza e inténtalo nuevamente.');
      return;
    }
    fila = canonica;
    final resultado = await _paymentsController.delete(
      row: fila,
      reportName: mesReporte ?? _reportes.activo.nombre,
      index: indice,
    );
    if (!resultado.succeeded) {
      if (!mounted) return;
      if (resultado.status == ReportPaymentStatus.conflict) {
        _aplicarSnapshotCanonico(fila, resultado.refreshedRow);
        await _cargarReportes();
        if (!mounted) return;
        _mostrarErrorNube(
          'El abono cambió en otro dispositivo. Los datos fueron actualizados; revísalos y confirma nuevamente.',
        );
      } else if (resultado.status == ReportPaymentStatus.cancelled) {
        _mostrarErrorNube(
            'La factura está anulada y no admite cambios financieros.');
      } else if (resultado.status == ReportPaymentStatus.permission) {
        _mostrarErrorNube('No tienes permisos para eliminar este abono.');
      } else if (resultado.status == ReportPaymentStatus.session) {
        _mostrarErrorNube('La sesion expiro. Inicia sesion nuevamente.');
      } else if (resultado.status == ReportPaymentStatus.network) {
        _mostrarErrorNube(
            'No hay conexion disponible. El abono no fue modificado.');
      } else if (resultado.status == ReportPaymentStatus.server) {
        _mostrarErrorNube(
            'El servidor rechazo la operacion. El abono no fue modificado.');
      } else if (resultado.status == ReportPaymentStatus.invalid) {
        _mostrarErrorNube(
            'Los datos del abono no son válidos. Actualiza e inténtalo nuevamente.');
      } else {
        _mostrarErrorNube(
          'No fue posible eliminar el abono por un error de red o del servidor. No se reintentó automáticamente.',
        );
      }
      return;
    }
    await _cargarReportes();
    await _actualizarConsumidoresDeAbonos();
    if (mesReporte != null && mounted) {
      setState(() => _versionCobrosMensuales++);
    }
    if (!mounted) return;
    setState(() {
      if (mesReporte == null) _asegurarFilaVacia();
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Abono eliminado correctamente.')),
    );
  }

  void _aplicarSnapshotCanonico(FilaVenta destino, FilaVenta? snapshot) {
    if (snapshot == null) return;
    destino
      ..referencia = snapshot.referencia
      ..venta = snapshot.venta
      ..operationalStatus = snapshot.operationalStatus;
    destino.abonos
      ..clear()
      ..addAll(snapshot.abonos.map((item) => Abono.fromJson(item.toJson())));
    while (destino.abonos.length < 2) {
      destino.abonos.add(Abono());
    }
    if (mounted) setState(() {});
  }

  Future<void> _agregarAbono(FilaVenta fila, {String? mesReporte}) async {
    await _editarAbono(
      fila,
      fila.abonos.length,
      nuevo: true,
      mesReporte: mesReporte,
    );
  }

  Future<void> _gestionarAbonosAdicionales(
    FilaVenta fila, {
    String? mesReporte,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ReportAdditionalPaymentsDialog(
        row: fila,
        onEdit: (index) => _editarAbono(
          fila,
          index,
          mesReporte: mesReporte,
        ),
        onAdd: () => _agregarAbono(fila, mesReporte: mesReporte),
      ),
    );
  }

  void _gestionarVendedores() {
    _navigate(ReportDestination.sellers);
  }

  Future<void> _guardar() async {
    await _guardarProgreso();
    if (!mounted) return;
    var mes = _reportes.activo.id;
    var desde = mes;
    var hasta = mes;
    var porRango = false;
    String? vendedor;
    final periodYears = _reportes.reportes.map((r) => r.anio).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final monthsByYear = <int, List<int>>{
      for (final year in periodYears)
        year: (_reportes.reportes
            .where((r) => r.anio == year)
            .map((r) => r.mes)
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a))),
    };
    int periodYear(String id) => int.parse(id.split('-').first);
    int periodMonth(String id) => int.parse(id.split('-').last);
    Widget periodSelector({
      required String value,
      required String label,
      required ValueChanged<String> onChanged,
    }) {
      final year = periodYear(value);
      final month = periodMonth(value);
      return HgMonthYearSelector(
        years: periodYears,
        monthsByYear: monthsByYear,
        selectedYear: year,
        selectedMonth: month,
        hierarchicalOnChanged: (selectedYear, selectedMonth) {
          if (selectedYear != null && selectedMonth != null) {
            onChanged(
              '$selectedYear-${selectedMonth.toString().padLeft(2, '0')}',
            );
          }
        },
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      );
    }

    final opcion = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, actualizar) => HgAlertDialog(
          title: const Text('Descargar PDF'),
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Descargar por rango'),
                  value: porRango,
                  onChanged: (value) => actualizar(() {
                    porRango = value ?? false;
                    desde = mes;
                    hasta = mes;
                  }),
                ),
                const SizedBox(height: 12),
                if (!porRango)
                  periodSelector(
                    value: mes,
                    label: 'Mes',
                    onChanged: (value) => actualizar(() => mes = value),
                  )
                else
                  Column(
                    children: [
                      periodSelector(
                        value: desde,
                        label: 'Desde',
                        onChanged: (value) => actualizar(() => desde = value),
                      ),
                      const SizedBox(height: 12),
                      periodSelector(
                        value: hasta,
                        label: 'Hasta',
                        onChanged: (value) => actualizar(() => hasta = value),
                      ),
                    ],
                  ),
                const SizedBox(height: 14),
                HgSelectField<String?>(
                  initialValue: vendedor,
                  decoration: const InputDecoration(
                    labelText: 'Contenido',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Todos los vendedores'),
                    ),
                    ..._vendedores.vendedores.map(
                      (v) => DropdownMenuItem<String?>(
                        value: v.codigo,
                        child: Text(v.etiqueta),
                      ),
                    ),
                  ],
                  onChanged: (v) => actualizar(() => vendedor = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.download),
              label: const Text('Descargar'),
            ),
          ],
        ),
      ),
    );
    if (opcion != true) return;
    if (!porRango) {
      desde = mes;
      hasta = mes;
    }
    if (desde.compareTo(hasta) > 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'El mes inicial no puede ser posterior al mes final.',
            ),
          ),
        );
      }
      return;
    }
    final reportes = _reportes.reportes
        .where((r) => r.id.compareTo(desde) >= 0 && r.id.compareTo(hasta) <= 0)
        .toList();
    if (reportes.isEmpty) {
      _mostrarErrorNube('No existe información para el período seleccionado.');
      return;
    }
    // Deliberadamente no usamos `ReporteMensual.filas`: esa lista solo tiene
    // los meses abiertos por la interfaz. La exportación siempre parte de un
    // snapshot explícito de Supabase.
    List<FilaVenta> todas;
    try {
      todas = await _supabaseReportes
          .obtenerFilasParaReportes(reportes.map((r) => r.nombre));
    } catch (error) {
      _mostrarErrorNube('No se pudieron consultar los datos del PDF: $error');
      return;
    }
    final filas = vendedor == null
        ? todas
        : todas.where((f) => f.vendedor == vendedor).toList();
    if (!filas.any((fila) => fila.tieneDatos)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay datos para generar este reporte.'),
        ),
      );
      return;
    }
    try {
      final resultado = await _exporter.guardar(
        filas,
        vendedor: vendedor,
        periodo: '${reportes.first.nombre} a ${reportes.last.nombre}',
        nombresVendedores: {
          for (final vendedor in _vendedores.vendedores)
            vendedor.codigo: vendedor.nombre,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(resultado.confirmationMessage)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar el reporte: $error')),
      );
    }
  }

  Future<void> _reiniciar() async {
    final reporteEliminar = _reportes.activo;
    final nombre = reporteEliminar.nombre;

    final confirmacionController = TextEditingController();

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, actualizar) => HgAlertDialog(
          title: const Text('Eliminar reporte'),
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Esta acción eliminará completamente el reporte de $nombre y todos sus datos guardados.',
                ),
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Para confirmar, escribe “$nombre”:'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: confirmacionController,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: nombre,
                    prefixIcon: const Icon(Icons.warning_amber_rounded),
                  ),
                  onChanged: (_) => actualizar(() {}),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: confirmacionController.text.trim() == nombre
                  ? () => Navigator.pop(context, true)
                  : null,
              style: FilledButton.styleFrom(backgroundColor: context.hg.danger),
              child: const Text('Eliminar definitivamente'),
            ),
          ],
        ),
      ),
    );

    confirmacionController.dispose();

    if (confirmado != true || !mounted) return;

    try {
      if (_reportes.reportes.length <= 1) {
        _mostrarErrorNube('No se puede eliminar el único reporte mensual.');
        return;
      }

      await _periodController.deleteActive();

      if (!mounted) return;

      _activarReporte(_reportes.activo);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Se eliminó el reporte de $nombre.')),
      );
    } catch (error) {
      _mostrarErrorNube('No se pudo eliminar el reporte: $error');
    }
  }

  Future<void> _eliminarReporteCliente() async {
    final candidatas = _filas.where((fila) => fila.tieneDatos).toList();
    if (candidatas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay reportes de clientes para eliminar.'),
        ),
      );
      return;
    }

    var seleccionada = candidatas.first;
    final elegir = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, actualizar) => HgAlertDialog(
          title: const Text('Eliminar reporte de un cliente'),
          content: SizedBox(
            width: 440,
            child: HgSelectField<int>(
              initialValue: seleccionada.numero,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Selecciona el cliente',
                border: OutlineInputBorder(),
              ),
              items: candidatas
                  .map(
                    (fila) => DropdownMenuItem(
                      value: fila.numero,
                      child: Text(
                        '${fila.cliente.isEmpty ? "Sin nombre" : fila.cliente} · Factura ${fila.numeroFactura.isEmpty ? fila.referencia : fila.numeroFactura}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (numero) {
                if (numero == null) return;
                actualizar(() {
                  seleccionada = candidatas.firstWhere(
                    (fila) => fila.numero == numero,
                  );
                });
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
    if (elegir != true || !mounted) return;

    final cliente = seleccionada.cliente.isEmpty
        ? 'la factura ${seleccionada.numeroFactura}'
        : seleccionada.cliente;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => HgAlertDialog(
        title: const Text('Confirmar eliminación'),
        content: Text(
          '¿Deseas eliminar del reporte de ${_reportes.activo.nombre} el registro de $cliente?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.hg.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sí, eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    final canonica = await _resolverFilaCanonica(seleccionada);
    if (canonica == null) {
      _mostrarErrorNube(
          'La factura ya no está disponible. Actualiza e inténtalo nuevamente.');
      return;
    }

    try {
      await _invoiceController.deleteInvoice(
        _filas,
        canonica,
        _reportes.activo.nombre,
      );
      if (!mounted) return;
      await _cargarReportes();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Se eliminó el reporte de $cliente.')),
      );
    } catch (error) {
      _mostrarErrorNube('No se pudo eliminar el reporte de $cliente: $error');
    }
  }

  List<MapEntry<int, FilaVenta>> get _filasVisibles {
    return _visibleRowsForBuild ??= _filterEngine.filter(
      rows: _filas,
      criteria: _filtersController.criteria,
    );
  }

  // ignore: unused_element
  Future<void> _filtrarColumna(String columna, String titulo) async {
    final controller = TextEditingController(text: _filtrosColumnas[columna]);
    final valor = await showDialog<String>(
      context: context,
      builder: (context) => HgAlertDialog(
        title: Text('Filtrar $titulo'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Valor que debe contener',
            prefixIcon: Icon(Icons.filter_alt),
            border: OutlineInputBorder(),
          ),
          onSubmitted: (texto) => Navigator.pop(context, texto),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Quitar filtro'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (valor == null || !mounted) return;
    _actualizarFiltros(
        () => _filtersController.setColumnFilter(columna, valor));
  }

  void _ordenarColumna(String columna) {
    final mismaColumna = _filtersController.sortColumn == columna;
    _actualizarFiltros(
      () => _filtersController.setSort(
        columna,
        !mismaColumna || !_filtersController.sortAscending,
      ),
    );
  }

  Widget _encabezado(String titulo, String columna) {
    final activo = _filtersController.sortColumn == columna;
    final ascendente = _filtersController.sortAscending;
    return SizedBox(
      key: ValueKey('report-sort-header-$columna'),
      width: double.infinity,
      height: 34,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _ordenarColumna(columna),
          borderRadius: BorderRadius.circular(10),
          hoverColor: const Color(0xFF2D232E),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: double.infinity,
            padding: const EdgeInsets.only(left: 9, right: 6),
            decoration: BoxDecoration(
              color: activo ? const Color(0xFF482232) : Colors.transparent,
              border: Border.all(
                color: activo ? const Color(0xFFA84D70) : Colors.transparent,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    style: TextStyle(
                      color: activo ? Colors.white : context.hg.mutedText,
                      fontSize: 12,
                      fontWeight: activo ? FontWeight.w700 : FontWeight.w600,
                    ),
                    child: Text(titulo, overflow: TextOverflow.ellipsis),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(scale: animation, child: child),
                  ),
                  child: Container(
                    key: ValueKey('$columna-$activo-$ascendente'),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: activo
                          ? const Color(0xFFA84D70)
                          : const Color(0xFF3A293E),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      activo
                          ? (ascendente
                              ? Icons.arrow_upward
                              : Icons.arrow_downward)
                          : Icons.unfold_more,
                      color: activo ? Colors.white : const Color(0xFFC9A8D4),
                      size: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /* Legacy header implementation removed; direct sorting is handled above.
  Widget _encabezadoLegacy(String titulo, String columna) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            style: TextStyle(
              color: _filtersController.sortColumn == columna
                  ? const Color(0xFFF5EFF4)
                  : context.hg.mutedText,
              fontWeight: _filtersController.sortColumn == columna
                  ? FontWeight.w700
                  : FontWeight.w600,
            ),
            child: Text(titulo),
          ),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: 'Ordenar o filtrar $titulo',
            icon: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: _filtersController.sortColumn == columna
                    ? const Color(0xFF7A1F3D)
                    : Theme.of(context).colorScheme.secondaryContainer,
                border: Border.all(
                  color: _filtersController.sortColumn == columna
                      ? const Color(0xFFC9A8D4)
                      : Colors.transparent,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _filtersController.sortColumn == columna
                    ? (_filtersController.sortAscending
                        ? Icons.arrow_upward
                        : Icons.arrow_downward)
                    : _filtrosColumnas.containsKey(columna)
                        ? Icons.filter_alt
                        : Icons.unfold_more,
                color: _filtersController.sortColumn == columna
                    ? Colors.white
                    : context.hg.plum,
                size: 18,
              ),
            ),
            onSelected: (accion) {
              if (accion == 'asc' || accion == 'desc') {
                _actualizarFiltros(
                  () => _filtersController.setSort(
                    columna,
                    accion == 'asc',
                  ),
                );
              } else if (accion == 'filter') {
                _filtrarColumna(columna, titulo);
              } else {
                _actualizarFiltros(
                  () => _filtersController.setColumnFilter(columna, null),
                );
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'asc', child: Text('Orden ascendente')),
              const PopupMenuItem(
                  value: 'desc', child: Text('Orden descendente')),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'filter', child: Text('Filtrar…')),
              if (_filtrosColumnas.containsKey(columna))
                const PopupMenuItem(
                    value: 'clear', child: Text('Quitar filtro')),
            ],
          ),
        ],
      ); */

  Widget _encabezadoSinFiltro(String titulo) => Text(titulo);

  VentaMensual? get _monthlySummaryForActive {
    if (_reportes.reportes.isEmpty) return null;
    return _syncController.monthlySummary.paraPeriodo(
      _reportes.activo.anio,
      _reportes.activo.mes,
    );
  }

  double get _totalVentas => _monthlySummaryForActive?.valorVentas ?? 0;

  double get _totalPorCobrar => _monthlySummaryForActive?.valorPorCobrar ?? 0;

  double get _totalCobros =>
      (((_totalVentas - _totalPorCobrar).clamp(0, double.infinity) * 100)
              .roundToDouble() /
          100);

  // ignore: unused_element
  String get _descripcionFiltro {
    final partes = <String>[];
    if (_filtro.isNotEmpty) partes.add('Texto: $_filtro');
    if (_filtroVendedor.isNotEmpty) {
      partes.add('Vendedor: $_filtroVendedor');
    }
    if (_filtroEstado == 'pagados') partes.add('Pagados al 100%');
    if (_filtroEstado == 'pendientes') partes.add('Pendientes');
    if (_filtroEstado == 'anuladas') partes.add('Anuladas');
    if (_filtrosColumnas.isNotEmpty) {
      partes.add('${_filtrosColumnas.length} filtro(s) de columna');
    }
    return partes.join(' · ');
  }

  Widget _busquedaGeneral() => GeneralSearchScreen(
        onOpenCustomerProfile: (invoice) => _openCustomerProfile(invoice.row),
        onOpenDetail: (invoice) => _abrirDetalleFactura(
          invoice.row,
          mesReporte: invoice.reportMonth,
        ),
        onEditPayment: (invoice, index, {required isNew}) => _editarAbono(
          invoice.row,
          index,
          nuevo: isNew,
          mesReporte: invoice.reportMonth,
        ),
        onManageAdditionalPayments: (invoice) => _gestionarAbonosAdicionales(
          invoice.row,
          mesReporte: invoice.reportMonth,
        ),
        onPayInFull: (invoice) => _editarAbono(
          invoice.row,
          invoice.row.abonos.length,
          nuevo: true,
          pagoCompletoInicial: true,
          mesReporte: invoice.reportMonth,
        ),
        onReschedule: (invoice) => _reprogramarDesdeDetalle(invoice.row),
      );

  @override
  Widget build(BuildContext context) {
    // Several sections consume the same filtered rows during one build. Keep
    // one immutable result for that frame; the next build gets a fresh result
    // after data or criteria have changed.
    _visibleRowsForBuild = null;
    final showLastConfirmedData =
        _lifecycleState == ReportLifecycleState.recoverableError &&
            _activeReportId != null &&
            _reportes.reportes.isNotEmpty;
    if (_lifecycleState != ReportLifecycleState.ready &&
        !showLastConfirmedData) {
      return Scaffold(
        body: _estadoConexion(),
      );
    }
    if (_esReleaseMovil) return _vistaMovil();

    return Scaffold(
      body: Column(
        children: [
          _barraSuperior(),
          Expanded(
            child: _vistaCentroSincronizacion
                ? OfflineSyncCenterScreen(
                    onSync: _sincronizarTodoOffline,
                    preparation: _offlinePreparation)
                : _vistaDiagnostico
                    ? const DiagnosticLogsScreen()
                    : _vistaCatalogos
                        ? const CatalogsScreen()
                        : _vistaCalendario
                            ? PaymentCalendarView(
                                key: ValueKey(widget.calendarRequestId),
                                initialMonth: widget.initialCalendarDate,
                                initialDate: widget.initialCalendarDate,
                                onPaymentPersisted:
                                    _actualizarConsumidoresDeAbonos,
                                onPaymentCompleted: _ofrecerComprobante,
                                onOpenInvoiceDetail: _abrirDetalleDesdePerfil)
                            : _vistaCargaFacturas
                                ? CargaFacturasView(
                                    key: ValueKey(_reportes.activo.id),
                                    mes: _reportes.activo.mes,
                                    anio: _reportes.activo.anio,
                                    onVolver: _goBack,
                                    onFacturasGuardadas:
                                        _actualizarDesdeSupabase,
                                    vendedores: _vendedores.vendedores,
                                  )
                                : _vistaClientes
                                    ? ClientesScreen(
                                        onToggleTheme: widget.onCambiarTema,
                                        onOpenInvoiceDetail:
                                            _abrirDetalleDesdePerfil)
                                    : _vistaBusquedaGeneral
                                        ? _busquedaGeneral()
                                        : _vistaVendedores
                                            ? VendedoresContent(
                                                store: _vendedores)
                                            : _vistaEstadisticas
                                                ? const EstadisticasScreen()
                                                : _vistaCobrosMensuales
                                                    ? CobrosMensualesView(
                                                        key: ValueKey(
                                                            _versionCobrosMensuales),
                                                      )
                                                    : ReportDesktopContent(
                                                        header:
                                                            _encabezadoPagina,
                                                        summary: (layout) =>
                                                            _mostrarResumen
                                                                ? _tarjetasResumen(
                                                                    layout)
                                                                : const SizedBox
                                                                    .shrink(),
                                                        filters: (layout) =>
                                                            ReportDesktopFilters(
                                                          layout: layout,
                                                          search:
                                                              _campoBusquedaRedisenado(),
                                                          seller:
                                                              _filtroVendedorRedisenado(),
                                                          status:
                                                              _filtroEstadoRedisenado(),
                                                          paymentTerm:
                                                              _filtroPlazoWidget(
                                                                  compact:
                                                                      true),
                                                          clear: _botonBarra(
                                                              Icons
                                                                  .filter_alt_off_outlined,
                                                              'Limpiar filtros',
                                                              _limpiarFiltros),
                                                          deleteCustomer: _botonBarra(
                                                              Icons
                                                                  .person_remove_outlined,
                                                              'Eliminar cliente',
                                                              _eliminarReporteCliente),
                                                        ),
                                                        table: _tarjetaTabla(),
                                                      ),
          ),
        ],
      ),
    );
  }

  Widget _estadoConexion() {
    final mensaje = switch (_lifecycleState) {
      ReportLifecycleState.initializing => 'Cargando reportes…',
      ReportLifecycleState.noReports =>
        'No hay reportes confirmados para mostrar.',
      ReportLifecycleState.noSession =>
        'La sesión no está disponible. Inicia sesión para recuperar los datos.',
      ReportLifecycleState.recoverableError =>
        'No se pudo actualizar la conexión. Se conservarán los últimos datos disponibles.',
      ReportLifecycleState.ready => '',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(mensaje, textAlign: TextAlign.center),
      ),
    );
  }

  bool get _esReleaseMovil =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  // ignore: unused_element
}
