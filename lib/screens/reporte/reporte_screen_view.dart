// ignore_for_file: invalid_use_of_protected_member, unused_element

part of '../reporte_screen.dart';

extension _ReporteScreenView on _ReporteScreenState {
  ({Color foreground, Color background}) get _historicalSummaryColors =>
      reportSummaryColors(context.hg, ReportSummaryGroup.historical);

  ({Color foreground, Color background}) get _monthlySummaryColors =>
      reportSummaryColors(context.hg, ReportSummaryGroup.monthly);

  ReportInvoiceRow _crearFila(
    int indice,
    FilaVenta fila,
    ReportTableGeometry geometry,
  ) =>
      ReportEditableInvoiceRow(
        data: ReportEditableInvoiceRowData(
          number: fila.numero,
          reference: fila.referencia,
          customer: fila.cliente,
          businessName: fila.nombreComercial,
          customerId: fila.customerId,
          date: fila.fecha,
          invoiceNumber: fila.numeroFactura,
          seller:
              canonicalSellerCode(fila.vendedor, _vendedores.vendedores) ?? '',
          cancelledSellerOption: _ReporteScreenState._opcionAnul,
          nailPolish: fila.esmalte,
          sale: fila.venta,
          cancelled: fila.anulada,
          totalPayments: fila.totalAbonos,
          balance: fila.saldo,
          status: fila.tieneDatos
              ? reportRowStatus(invoiceStatus(fila))
              : ReportInvoiceRowStatus.normal,
          payments: fila.abonos
              .map((payment) => (
                    value: payment.valor,
                    receipt: payment.numeroRecibo,
                    comment: payment.comentario,
                  ))
              .toList(growable: false),
          sellers: _vendedores.vendedores
              .map((seller) => (
                    value: seller.codigo,
                    label: seller.etiqueta,
                    selectedLabel: seller.etiquetaCompacta,
                  ))
              .toList(growable: false),
          geometry: geometry,
          scale: _escalaReporte,
        ),
        onOpenDetail: fila.referencia.trim().isEmpty
            ? null
            : () => _abrirDetalleFactura(fila),
        onOpenCustomerProfile: fila.customerId?.trim().isNotEmpty == true
            ? () => _openCustomerProfile(fila)
            : null,
        onSellerChanged: (value) {
          unawaited(_actualizarVendedor(fila, value));
        },
        onNailPolishChanged: (text) {
          unawaited(_actualizarEsmalte(fila, int.tryParse(text) ?? 0));
        },
        onPaymentPressed: (paymentIndex) => _editarAbono(fila, paymentIndex),
        onAdditionalPayments: () => _gestionarAbonosAdicionales(fila),
      ).row(context);

  ButtonStyle get _estiloAccionMovil => FilledButton.styleFrom(
        foregroundColor: context.hg.plum,
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      );

  Widget _tarjetaTabla() => ReportTableSection(
        geometry: _reportLayout.table,
        rows: _filasVisibles
            .map(
                (item) => _crearFila(item.key, item.value, _reportLayout.table))
            .toList(),
        scale: _escalaReporte,
        headingFontSize: _reportLayout.tableHeadingFontSize,
        dataFontSize: _reportLayout.tableFontSize,
        headerBuilder: (label, filterKey) => filterKey == null
            ? _encabezadoSinFiltro(label)
            : _encabezado(label, filterKey),
        onDeleteReport: _reiniciar,
      );

  Widget _botonBarra(
    IconData icono,
    String texto,
    VoidCallback? accion, {
    bool borde = false,
  }) =>
      OutlinedButton.icon(
        onPressed: accion,
        icon: Icon(icono, size: 17),
        label: Text(texto),
        style: OutlinedButton.styleFrom(
          backgroundColor: borde
              ? Colors.white
              : Theme.of(context).colorScheme.secondaryContainer,
          foregroundColor: context.hg.plum,
          side: BorderSide(
            color: borde
                ? Theme.of(context).colorScheme.outlineVariant
                : Colors.transparent,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        ),
      );

  Widget _filtroEstadoRedisenado() => SizedBox(
        width: 130,
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _filtroEstado,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          items: const [
            DropdownMenuItem(value: 'todos', child: Text('Estado: Todos')),
            DropdownMenuItem(value: 'pagados', child: Text('Pagados')),
            DropdownMenuItem(value: 'pendientes', child: Text('Pendientes')),
            DropdownMenuItem(value: 'anuladas', child: Text('Anuladas')),
          ],
          onChanged: (v) =>
              _actualizarFiltros(() => _filtroEstado = v ?? 'todos'),
        ),
      );

  Widget _filtroVendedorRedisenado() => SizedBox(
        width: 145,
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _filtroVendedor,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('Vendedor: Todos')),
            ..._vendedores.vendedores.map(
              (v) => DropdownMenuItem(
                value: v.codigo,
                child: Tooltip(
                  message: v.etiqueta,
                  child: Text(v.etiquetaCompacta),
                ),
              ),
            ),
          ],
          onChanged: (v) => _actualizarFiltros(() => _filtroVendedor = v ?? ''),
        ),
      );

  List<int> get _plazosDisponibles {
    final values =
        _filas.map((fila) => fila.paymentTermDays).whereType<int>().toSet();
    final selected = int.tryParse(_filtroPlazo);
    if (selected != null) values.add(selected);
    return values.toList()..sort();
  }

  Widget _filtroPlazoWidget({bool compact = false}) => SizedBox(
        width: compact ? 155 : 180,
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _filtroPlazo,
          decoration: InputDecoration(
            labelText: 'Días de pago',
            isDense: compact,
            border: const OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem(value: '', child: Text('Todos')),
            const DropdownMenuItem(
                value: 'sin_establecer', child: Text('Sin establecer')),
            ..._plazosDisponibles.map((days) => DropdownMenuItem(
                value: '$days',
                child: Text('$days ${days == 1 ? 'día' : 'días'}'))),
          ],
          onChanged: (value) =>
              _actualizarFiltros(() => _filtroPlazo = value ?? ''),
        ),
      );

  Widget _campoBusquedaRedisenado() => TextField(
        controller: _busquedaController,
        onChanged: (v) => _actualizarFiltros(() => _filtro = v.trim()),
        decoration: InputDecoration(
          hintText: 'Buscar referencia, factura, cliente o nombre comercial',
          prefixIcon: const Icon(Icons.search, size: 19),
          suffixIcon: _filtro.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _busquedaController.clear();
                    _actualizarFiltros(() => _filtro = '');
                  },
                  icon: const Icon(Icons.close, size: 18),
                ),
          filled: true,
          fillColor: context.hg.input,
          isDense: true,
        ),
      );

  Future<void> _guardarResumenMensual() async {
    await _guardarProgreso();
    if (!mounted) return;
    final filas = _filas.where((fila) => fila.tieneDatos).toList();
    if (filas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay datos para generar el reporte.')),
      );
      return;
    }
    try {
      final resultado = await _exporter.guardarResumenMensual(
        filas,
        periodo: _reportes.activo.nombre,
        nombresVendedores: {
          for (final vendedor in _vendedores.vendedores)
            vendedor.etiqueta: vendedor.nombre,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(resultado.confirmationMessage)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('No se pudo guardar el reporte mensual: $error')),
      );
    }
  }

  void _abrirCargaFacturas() => _navigate(ReportDestination.invoiceImport);

  Widget _tarjetasResumen(ReportResponsiveLayout layout) => ReportSummaryCards(
        layout: layout,
        historicalAggregates: _historicalAggregates,
        monthlyValues: [
          '\$${_totalVentas.toStringAsFixed(2)}',
          '\$${_totalCobros.toStringAsFixed(2)}',
          '\$${_totalPorCobrar.toStringAsFixed(2)}',
        ],
        historicalColors: _historicalSummaryColors,
        monthlyColors: _monthlySummaryColors,
        labels: reportSummaryLabels,
      );

  Widget _encabezadoPagina(ReportResponsiveLayout layout) =>
      ReportDesktopHeader(
        layout: layout,
        reports: _reportes.reportes,
        activeReportId: _reportes.reportes.isEmpty ? null : _reportes.activo.id,
        invoiceCount: _facturas.cantidad,
        showSummary: _mostrarResumen,
        onCreateMonth: _nuevoReporte,
        onToggleSummary: _setMostrarResumen,
        onImportInvoices: _abrirCargaFacturas,
        onReportChanged: (id) async {
          if (id == null) return;
          await _guardarProgreso();
          _activarReporte(_reportes.reportes.firstWhere((r) => r.id == id));
        },
      );

  Widget _pestana(String texto, bool activa, VoidCallback accion) => TextButton(
        onPressed: accion,
        style: TextButton.styleFrom(
          foregroundColor: activa ? Colors.white : Colors.white70,
          backgroundColor:
              activa ? Colors.white.withValues(alpha: .14) : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(
          texto,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: activa ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      );

  Widget _barraSuperior() => ReportDesktopTopBar(
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isPrimaryReportDestination(_destination)) ...[
              IconButton(
                tooltip: 'Atrás',
                onPressed: _goBack,
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
              const SizedBox(width: 4),
            ],
            ReportLogoMenu(
              destination: _destination,
              onSelected: (destination) {
                if (destination == ReportDestination.sellers) {
                  _gestionarVendedores();
                } else {
                  _navigate(destination);
                }
              },
            ),
          ],
        ),
        navigation: [
          _pestana('Reporte de ventas', _destination == ReportDestination.sales,
              _mostrarReporteVentas),
          _pestana('Búsqueda general', _vistaBusquedaGeneral,
              () => _navigate(ReportDestination.globalSearch)),
          _pestana('Reportes mensuales', _vistaCobrosMensuales,
              () => _navigate(ReportDestination.monthlyCollections)),
          _pestana('Clientes', _vistaClientes, _mostrarClientes),
          _pestana('Catálogos', _vistaCatalogos,
              () => _navigate(ReportDestination.catalogs)),
        ],
        onCalendar: _abrirRecordatorios,
        onVerifyInvoices: _verificarFacturas,
        calendarActive: _vistaCalendario,
        onRefresh: _actualizando ? null : _actualizarDesdeSupabase,
        refreshing: _actualizando,
        onToggleTheme: widget.onCambiarTema,
        darkMode: widget.modoOscuro,
        onLogout: widget.onCerrarSesion,
        onProfileSwitch: widget.onPerfilCambiar ?? (_) async => false,
        onProfileLogout: widget.onPerfilCerrar ?? () async {},
      );

  Widget _datoMovil(String etiqueta, String valor, {Color? color}) => SizedBox(
        width: 88,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              etiqueta.toUpperCase(),
              style: TextStyle(
                color: context.hg.mutedText,
                fontSize: 9,
                letterSpacing: .5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              valor,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );

  Widget _campoEditableMovil(
    String etiqueta,
    String valor,
    String sugerencia,
    ValueChanged<String> asignar,
    FilaVenta fila,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiqueta.toUpperCase(),
          style: TextStyle(
            color: context.hg.mutedText,
            fontSize: 10,
            letterSpacing: .6,
          ),
        ),
        const SizedBox(height: 5),
        TextFormField(
          initialValue: valor,
          decoration: InputDecoration(
            hintText: sugerencia,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
          ),
          onChanged: (texto) {
            setState(() {
              asignar(texto);
              _asegurarFilaVacia();
            });
            _guardarProgreso();
            _guardarFilaNube(fila);
          },
        ),
      ],
    );
  }

  Widget _textoCampoMovil(
    String etiqueta,
    String valor, {
    VoidCallback? onTap,
    Key? key,
  }) {
    final content = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            etiqueta.toUpperCase(),
            style: TextStyle(
              color: context.hg.mutedText,
              fontSize: 10,
              letterSpacing: .6,
            ),
          ),
          const SizedBox(height: 3),
          Row(children: [
            Expanded(
              child: Text(
                valor,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.open_in_new,
                size: 15,
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
          ]),
        ],
      ),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      label: 'Abrir detalle de la factura $valor',
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: content,
        ),
      ),
    );
  }

  Widget _tarjetaFilaMovil(FilaVenta fila) {
    final sellerCode = canonicalSellerCode(
      fila.vendedor,
      _vendedores.vendedores,
    );
    Vendedor? seller;
    for (final candidate in _vendedores.vendedores) {
      if (candidate.codigo == sellerCode) {
        seller = candidate;
        break;
      }
    }
    return ReportMobileInvoiceCard(
      data: ReportMobileInvoiceCardData(
        number: fila.numero,
        customerName: fila.cliente,
        reference: fila.referencia,
        invoiceNumber: fila.numeroFactura,
        balance: fila.saldo,
        cancelled: fila.anulada,
        paid: fila.pagada,
        partialPayment: fila.abonoParcial,
        statusLabel: invoiceStatusLabel(invoiceStatus(fila)),
        seller: sellerCode ?? '',
        sellerDisplay: fila.anulada
            ? (seller?.etiquetaCompacta ?? 'No aplica')
            : (seller?.etiquetaCompacta ?? fila.vendedorVisible),
        sellerTooltip: seller?.etiqueta ?? fila.vendedorVisible,
        nailPolish: fila.esmalteVisible,
        sellers: _vendedores.vendedores
            .map((seller) => (
                  value: seller.codigo,
                  label: seller.etiqueta,
                  selectedLabel: seller.etiquetaCompacta,
                ))
            .toList(growable: false),
        onSellerChanged: (value) => unawaited(_actualizarVendedor(fila, value)),
      ),
      onOpenDetail: fila.referencia.trim().isEmpty
          ? null
          : () => _abrirDetalleFactura(fila),
    );
  }

  Widget _listaMovil() {
    final filas = _filasVisibles.map((item) => item.value).toList();
    return ReportMobileInvoiceList(
      invoices: filas,
      itemBuilder: (context, fila) => _tarjetaFilaMovil(fila),
    );
  }

  Widget _filtroEstadoMovil() {
    const options = [
      ('todos', 'Todas'),
      ('pendientes', 'Pendientes'),
      ('abonos', 'Abono'),
      ('vencidas', 'Vencidas'),
      ('pagados', 'Pagadas'),
      ('anuladas', 'Anuladas'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          for (final option in options) ...[
            ChoiceChip(
              label: Text(option.$2),
              selected: _filtroEstado == option.$1,
              onSelected: (_) =>
                  _actualizarFiltros(() => _filtroEstado = option.$1),
              visualDensity: VisualDensity.compact,
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: _filtroEstado == option.$1
                    ? FontWeight.w700
                    : FontWeight.w400,
              ),
              side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant),
              selectedColor: context.hg.burgundy,
              backgroundColor: Colors.transparent,
            ),
            const SizedBox(width: 7),
          ],
        ],
      ),
    );
  }

  Widget _filtroVendedorMovil() => DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _filtroVendedor,
        decoration: InputDecoration(
          labelText: 'Vendedor',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(999)),
        ),
        items: [
          const DropdownMenuItem(value: '', child: Text('Todos')),
          ..._vendedores.vendedores.map(
            (v) => DropdownMenuItem(
              value: v.codigo,
              child: Tooltip(
                message: v.etiqueta,
                child: Text(v.etiquetaCompacta),
              ),
            ),
          ),
        ],
        onChanged: (v) => _actualizarFiltros(() => _filtroVendedor = v ?? ''),
      );

  Widget _campoBusquedaMovil() => TextField(
        controller: _busquedaController,
        onChanged: (valor) => _actualizarFiltros(() => _filtro = valor.trim()),
        decoration: InputDecoration(
          hintText: 'Buscar factura, cliente o vendedor',
          hintStyle: TextStyle(color: context.hg.mutedText, fontSize: 13),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: context.hg.burgundy,
          ),
          suffixIcon: _filtro.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Limpiar búsqueda',
                  onPressed: () {
                    _busquedaController.clear();
                    _actualizarFiltros(() => _filtro = '');
                  },
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
          filled: true,
          fillColor: context.hg.input,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      );

  Widget _resumenMovil() => ReportMobileSummary(
        historicalAggregates: _historicalAggregates,
        monthlyValues: [
          '\$${_totalVentas.toStringAsFixed(2)}',
          '\$${_totalCobros.toStringAsFixed(2)}',
          '\$${_totalPorCobrar.toStringAsFixed(2)}',
        ],
        historicalColors: _historicalSummaryColors,
        monthlyColors: _monthlySummaryColors,
        labels: reportSummaryLabels,
        onToggleDetail: () => _setMostrarResumen(false),
      );

  Widget _encabezadoMovil() => ReportMobileHeader(
        reports: _reportes.reportes,
        activeReportId: _reportes.reportes.isEmpty ? null : _reportes.activo.id,
        showSummary: _mostrarResumen,
        onReportChanged: (id) async {
          if (id == null) return;
          await _guardarProgreso();
          _activarReporte(_reportes.reportes.firstWhere((r) => r.id == id));
        },
        onToggleSummary: _setMostrarResumen,
        onCreateMonth: _nuevoReporte,
        onImportInvoices: _abrirCargaFacturas,
      );

  Widget _vistaMovil() => ReportMobileScaffold(
        body: _vistaMovilBody(),
        selectedDestination: _destination,
        logoMenu: ReportLogoMenu(
          destination: _destination,
          onVerifyInvoices: _verificarFacturas,
          onSelected: (destination) {
            if (destination == ReportDestination.sellers) {
              _gestionarVendedores();
            } else {
              _navigate(destination);
            }
          },
        ),
        selectedNavigationIndex: mobileNavigationIndex(_destination),
        navigationDestinations: mobileReportNavigationDestinations,
        onNavigationSelected: (index) =>
            _navigate(destinationForMobileIndex(index)),
        onCalendar: () => _navigate(ReportDestination.calendar),
        onBack: _goBack,
        onOpenCollections: () =>
            _navigate(ReportDestination.monthlyCollections),
        onOpenCatalogs: () => _navigate(ReportDestination.catalogs),
        onOpenNotifications: () {
          Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const PaymentRemindersScreen()));
        },
        onOpenUpdates: () {
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => UpdatesScreen()));
        },
        onRefresh: _actualizarDesdeSupabase,
        onToggleTheme: () => widget.onCambiarTema?.call(),
        onLogout: () => widget.onCerrarSesion?.call(),
        onProfileSwitch: widget.onPerfilCambiar ?? (_) async => false,
        onProfileLogout: widget.onPerfilCerrar ?? () async {},
        floatingActionButton: _vistaCobrosMensuales ||
                _vistaEstadisticas ||
                _vistaVendedores ||
                _vistaClientes ||
                _vistaBusquedaGeneral ||
                _vistaCalendario ||
                _vistaCargaFacturas ||
                _vistaCatalogos ||
                _vistaDiagnostico
            ? null
            : FloatingActionButton.extended(
                onPressed: _guardar,
                backgroundColor: context.hg.burgundy,
                foregroundColor: Colors.white,
                elevation: 5,
                icon: const Icon(Icons.download, size: 19),
                label: const Text(
                  'PDF',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
        showBackButton: !isPrimaryReportDestination(_destination),
        collectionsActive: _vistaCobrosMensuales,
        catalogsActive: _vistaCatalogos,
        showUpdates: _esAndroid,
        refreshing: _actualizando,
        darkMode: widget.modoOscuro,
      );

  Widget _vistaMovilBody() => _vistaDiagnostico
      ? const SafeArea(child: DiagnosticLogsScreen())
      : _vistaCatalogos
          ? const SafeArea(child: CatalogsScreen())
          : _vistaCalendario
              ? PaymentCalendarView(
                  key: ValueKey(widget.calendarRequestId),
                  initialMonth: widget.initialCalendarDate,
                  initialDate: widget.initialCalendarDate,
                  onPaymentPersisted: _actualizarConsumidoresDeAbonos,
                  onPaymentCompleted: _ofrecerComprobante,
                  onOpenInvoiceDetail: _abrirDetalleDesdePerfil)
              : _vistaCargaFacturas
                  ? CargaFacturasView(
                      key: ValueKey(_reportes.activo.id),
                      mes: _reportes.activo.mes,
                      anio: _reportes.activo.anio,
                      onVolver: _goBack,
                      onFacturasGuardadas: _actualizarDesdeSupabase,
                      vendedores: _vendedores.vendedores,
                    )
                  : _vistaVendedores
                      ? SafeArea(child: VendedoresContent(store: _vendedores))
                      : _vistaClientes
                          ? SafeArea(
                              child: ClientesScreen(
                                onOpenInvoiceDetail: _abrirDetalleDesdePerfil,
                              ),
                            )
                          : _vistaBusquedaGeneral
                              ? SafeArea(child: _busquedaGeneral())
                              : _vistaEstadisticas
                                  ? const SafeArea(child: EstadisticasScreen())
                                  : _vistaCobrosMensuales
                                      ? SafeArea(
                                          child: CobrosMensualesView(
                                              key: ValueKey(
                                                  _versionCobrosMensuales)),
                                        )
                                      : SafeArea(
                                          child: CustomScrollView(
                                            keyboardDismissBehavior:
                                                ScrollViewKeyboardDismissBehavior
                                                    .onDrag,
                                            slivers: [
                                              SliverPadding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                        14, 16, 14, 8),
                                                sliver: SliverList.list(
                                                  children: [
                                                    _encabezadoMovil(),
                                                    const SizedBox(height: 14),
                                                    if (_mostrarResumen) ...[
                                                      _resumenMovil(),
                                                      const SizedBox(
                                                          height: 14),
                                                    ],
                                                    ReportMobileFilterControls(
                                                      search:
                                                          _campoBusquedaMovil(),
                                                      seller:
                                                          _filtroVendedorMovil(),
                                                      status:
                                                          _filtroEstadoMovil(),
                                                      paymentTerm:
                                                          _filtroPlazoWidget(),
                                                      monthlyReportAction: Row(
                                                        children: [
                                                          Expanded(
                                                            child: FilledButton
                                                                .tonalIcon(
                                                              onPressed:
                                                                  _guardarResumenMensual,
                                                              style:
                                                                  _estiloAccionMovil,
                                                              icon: const Icon(
                                                                  Icons
                                                                      .analytics_outlined,
                                                                  size: 17),
                                                              label: const Text(
                                                                  'Reporte mensual'),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                      clearAction: SizedBox(
                                                        width: double.infinity,
                                                        child:
                                                            OutlinedButton.icon(
                                                          onPressed:
                                                              _limpiarFiltros,
                                                          icon: const Icon(Icons
                                                              .filter_alt_off_outlined),
                                                          label: const Text(
                                                              'Limpiar filtros y orden'),
                                                        ),
                                                      ),
                                                      deleteCustomerAction:
                                                          SizedBox(
                                                        width: double.infinity,
                                                        child:
                                                            OutlinedButton.icon(
                                                          onPressed:
                                                              _eliminarReporteCliente,
                                                          style: OutlinedButton
                                                              .styleFrom(
                                                            foregroundColor:
                                                                context.hg.plum,
                                                            backgroundColor:
                                                                context
                                                                    .hg.panel,
                                                            side: BorderSide(
                                                              color: Theme.of(
                                                                      context)
                                                                  .colorScheme
                                                                  .outlineVariant,
                                                            ),
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              vertical: 11,
                                                            ),
                                                            shape:
                                                                RoundedRectangleBorder(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          999),
                                                            ),
                                                          ),
                                                          icon: const Icon(Icons
                                                              .person_remove_outlined),
                                                          label: const Text(
                                                              'Eliminar cliente'),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 16),
                                                    Row(
                                                      children: [
                                                        Text(
                                                          'Clientes',
                                                          style: TextStyle(
                                                            color:
                                                                context.hg.plum,
                                                            fontSize: 13,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                        const Spacer(),
                                                        Text(
                                                          '${_filasVisibles.length} registros',
                                                          style: TextStyle(
                                                            color: context
                                                                .hg.mutedText,
                                                            fontSize: 11,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    if (_descripcionFiltro
                                                        .isNotEmpty) ...[
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        _descripcionFiltro,
                                                        style: TextStyle(
                                                          color: context
                                                              .hg.mutedText,
                                                          fontSize: 12,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              _listaMovil(),
                                              ReportMobileDeleteFooter(
                                                onDelete: _reiniciar,
                                                backgroundColor:
                                                    context.hg.danger,
                                              ),
                                            ],
                                          ),
                                        );
}
