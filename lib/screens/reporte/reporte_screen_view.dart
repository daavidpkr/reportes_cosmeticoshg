// ignore_for_file: invalid_use_of_protected_member, unused_element

part of '../reporte_screen.dart';

extension _ReporteScreenView on _ReporteScreenState {
  ({Color foreground, Color background}) get _historicalSummaryColors =>
      reportSummaryColors(context.hg, ReportSummaryGroup.historical);

  ({Color foreground, Color background}) get _monthlySummaryColors =>
      reportSummaryColors(context.hg, ReportSummaryGroup.monthly);

  Widget _abonosAdicionales(FilaVenta fila) => SizedBox(
        width: 42 * _escalaReporte,
        height: ReportPaymentButton.touchHeight,
        child: IconButton.filledTonal(
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          tooltip: fila.abonos.length > 2
              ? 'Ver o añadir abonos (${fila.abonos.length - 2})'
              : 'Añadir otro abono a esta fila',
          onPressed: () => _gestionarAbonosAdicionales(fila),
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.add, size: 20 * _escalaReporte),
              if (fila.abonos.length > 2)
                Positioned(
                  right: -9,
                  top: -9,
                  child: CircleAvatar(
                    radius: 8,
                    child: Text(
                      '${fila.abonos.length - 2}',
                      style: const TextStyle(fontSize: 9),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _botonAbono(FilaVenta fila, int indice) {
    final abono = fila.abonos[indice];
    return ReportPaymentButton(
      payment: abono,
      tooltip: abono.valor == 0
          ? 'Añadir abono'
          : 'Número de recibo: '
              '${abono.numeroRecibo?.toString() ?? 'Sin número de recibo (registro histórico)'}\n'
              'Comentario: ${abono.comentario.isEmpty ? 'Sin comentario' : abono.comentario}',
      fontSize: 14 * _escalaReporte,
      onPressed: fila.anulada ? null : () => _editarAbono(fila, indice),
    );
  }

  Widget _entrada(
    String valor,
    double ancho,
    ValueChanged<String> alCambiar, {
    bool enviar = false,
  }) =>
      SizedBox(
        width: ancho,
        child: TextFormField(
          initialValue: valor,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 7, vertical: 10),
            border: OutlineInputBorder(),
          ),
          onChanged: alCambiar,
          onFieldSubmitted: enviar ? alCambiar : null,
        ),
      );

  Widget _entradaEntera(FilaVenta fila) => SizedBox(
        width: 58 * _escalaReporte,
        child: TextFormField(
          initialValue: fila.esmalte == 0 ? '' : '${fila.esmalte}',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 7, vertical: 10),
            border: OutlineInputBorder(),
          ),
          onChanged: (texto) {
            setState(() {
              fila.esmalte = int.tryParse(texto) ?? 0;
              _asegurarFilaVacia();
            });
            _guardarProgreso();
            _guardarFilaNube(fila);
          },
        ),
      );

  Widget _selectorVendedor(FilaVenta fila, ReportTableGeometry geometry) =>
      SizedBox(
        width: geometry.sellerWidth,
        child: DropdownButtonFormField<String>(
          initialValue: fila.vendedor.isEmpty ? null : fila.vendedor,
          isExpanded: true,
          icon: const SizedBox.shrink(),
          hint: const Text('Escoger'),
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            border: OutlineInputBorder(),
          ),
          items: _vendedores.vendedores
              .map(
            (item) => DropdownMenuItem<String>(
              value: item.etiqueta,
              child: Text(item.etiqueta, overflow: TextOverflow.ellipsis),
            ),
          )
              .followedBy(const [
            DropdownMenuItem<String>(
              value: _ReporteScreenState._opcionAnul,
              child: Text(_ReporteScreenState._opcionAnul),
            ),
            DropdownMenuItem<String>(
              value: _ReporteScreenState._opcionAnulada,
              child: Text(_ReporteScreenState._opcionAnulada),
            ),
          ]).toList(),
          selectedItemBuilder: (_) => _vendedores.vendedores
              .map<Widget>(
            (item) => Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  item.codigo.isEmpty ? item.nombre : item.codigo,
                  maxLines: 1,
                ),
              ),
            ),
          )
              .followedBy(const [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_ReporteScreenState._opcionAnul),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_ReporteScreenState._opcionAnulada),
            ),
          ]).toList(),
          onChanged: (valor) {
            setState(() {
              fila.vendedor = valor ?? '';
              _asegurarFilaVacia();
            });
            _guardarProgreso();
            _guardarFilaNube(fila);
          },
        ),
      );

  Widget _abonosAdicionalesLectura(FilaVenta fila) {
    if (fila.abonos.length <= 2) return const SizedBox.shrink();
    return Tooltip(
      message: fila.abonos.skip(2).indexed.map((item) {
        return 'Abono ${item.$1 + 3}: \$${item.$2.valor.toStringAsFixed(2)}';
      }).join('\n'),
      child: Chip(label: Text('+${fila.abonos.length - 2}')),
    );
  }

  Widget _textoTablaLargo(String texto, double ancho) => Tooltip(
        message: texto,
        child: SizedBox(
          width: ancho,
          child: Text(
            texto,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );

  Widget _enlaceCliente(
    FilaVenta fila,
    String texto,
    double ancho,
    String campo,
  ) {
    final enabled = fila.customerId?.trim().isNotEmpty == true;
    return Semantics(
      button: enabled,
      label: enabled ? 'Abrir perfil por $campo: $texto' : texto,
      child: Tooltip(
        message: enabled ? 'Abrir perfil del cliente' : texto,
        child: InkWell(
          onTap: enabled ? () => _openCustomerProfile(fila) : null,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 48, maxWidth: ancho),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                texto,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    );
  }

  ReportInvoiceRow _crearFila(
    int indice,
    FilaVenta fila,
    ReportTableGeometry geometry,
  ) =>
      ReportInvoiceRow(
        status: fila.tieneDatos
            ? reportRowStatus(invoiceStatus(fila))
            : ReportInvoiceRowStatus.normal,
        data: DataRow(
          key: ValueKey(fila.numero),
          cells: [
            DataCell(
              Container(
                width: 24 * _escalaReporte,
                height: 24 * _escalaReporte,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${fila.numero}',
                  style: TextStyle(
                    color: context.hg.plum,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            DataCell(
              SizedBox(
                width: 72 * _escalaReporte,
                child: Center(
                  child: Text(
                    visibleTableReference(fila.referencia),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              onTap: fila.referencia.trim().isEmpty
                  ? null
                  : () => _abrirDetalleFactura(fila),
            ),
            DataCell(_enlaceCliente(
              fila,
              fila.cliente,
              geometry.clientWidth,
              'nombre',
            )),
            DataCell(
              _enlaceCliente(
                fila,
                fila.nombreComercial,
                geometry.businessNameWidth,
                'nombre comercial',
              ),
            ),
            DataCell(Text(fila.fecha)),
            DataCell(Text(fila.numeroFactura)),
            DataCell(_selectorVendedor(fila, geometry)),
            DataCell(_entradaEntera(fila)),
            DataCell(Text(fila.anulada
                ? 'ANULADA'
                : '\$${fila.venta.toStringAsFixed(2)}')),
            DataCell(_botonAbono(fila, 0)),
            DataCell(_botonAbono(fila, 1)),
            DataCell(_abonosAdicionales(fila)),
            DataCell(Text(fila.anulada
                ? 'ANULADA'
                : '\$${fila.totalAbonos.toStringAsFixed(2)}')),
            DataCell(
              Text(
                fila.anulada ? 'ANULADA' : '\$${fila.saldo.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );

  Widget _tablaCompartida({
    required ReportInvoiceTableMode mode,
    required ReportTableGeometry geometry,
    required List<ReportInvoiceRow> filas,
  }) =>
      ReportInvoiceTable(
        mode: mode,
        geometry: geometry,
        scale: _escalaReporte,
        headingFontSize: _reportLayout.tableHeadingFontSize,
        dataFontSize: _reportLayout.tableFontSize,
        headerBuilder: (label, filterKey) => filterKey == null
            ? _encabezadoSinFiltro(label)
            : _encabezado(label, filterKey),
        rows: filas,
      );

  Widget _tabla() {
    final geometry = _reportLayout.table;
    return ReportTableContentFrame(
      minimumWidth: geometry.tableWidth,
      table: _tablaCompartida(
        geometry: geometry,
        mode: ReportInvoiceTableMode.editable,
        filas: _filasVisibles
            .map((item) => _crearFila(item.key, item.value, geometry))
            .toList(),
      ),
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 28, 12),
        child: FilledButton.icon(
          onPressed: _reiniciar,
          style: FilledButton.styleFrom(
            backgroundColor: context.hg.danger,
            visualDensity: VisualDensity.compact,
          ),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: const Text('Eliminar reporte'),
        ),
      ),
    );
  }

  Widget _tarjetaTabla() => Container(
        key: const ValueKey('report-table-container'),
        decoration: BoxDecoration(
          color: context.hg.panel,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: _tabla(),
      );

  // Conservada como referencia del flujo compacto anterior.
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
            const DropdownMenuItem(
              value: _ReporteScreenState._opcionAnulada,
              child: Text(_ReporteScreenState._opcionAnulada),
            ),
            ..._vendedores.vendedores.map(
              (v) =>
                  DropdownMenuItem(value: v.etiqueta, child: Text(v.etiqueta)),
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

  Widget _barraRedisenada(ReportResponsiveLayout layout) => Container(
        key: const ValueKey('report-toolbar'),
        padding: EdgeInsets.all(layout.compact ? 8 : 12),
        decoration: BoxDecoration(
          color: context.hg.panel,
          borderRadius: BorderRadius.circular(14),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: LayoutBuilder(builder: (context, constraints) {
          final actions = <Widget>[
            _filtroVendedorRedisenado(),
            _filtroEstadoRedisenado(),
            _filtroPlazoWidget(compact: true),
            _botonBarra(
              Icons.filter_alt_off_outlined,
              'Limpiar filtros',
              _limpiarFiltros,
            ),
            _botonBarra(
              Icons.person_remove_outlined,
              'Eliminar cliente',
              _eliminarReporteCliente,
            ),
            FilledButton.icon(
              onPressed: _guardar,
              icon: const Icon(Icons.download, size: 18),
              label: const Text('Descargar PDF'),
            ),
            FilledButton.icon(
              onPressed: _guardarResumenMensual,
              icon: const Icon(Icons.analytics_outlined, size: 18),
              label: const Text('Generar reporte mensual'),
            ),
          ];
          final singleLine = constraints.maxWidth >= 1450;
          if (singleLine) {
            return Row(
              children: [
                Expanded(child: _campoBusquedaRedisenado()),
                SizedBox(width: layout.compact ? 6 : 10),
                for (var index = 0; index < actions.length; index++) ...[
                  actions[index],
                  if (index < actions.length - 1)
                    SizedBox(width: layout.compact ? 6 : 10),
                ],
              ],
            );
          }
          return Wrap(
            spacing: layout.compact ? 6 : 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width:
                    constraints.maxWidth >= 1180 ? 280 : constraints.maxWidth,
                child: _campoBusquedaRedisenado(),
              ),
              ...actions,
            ],
          );
        }),
      );

  Widget _kpi(
    String titulo,
    String valor,
    IconData icono,
    Color color,
    Color fondo, {
    required ReportResponsiveLayout layout,
    bool ultimo = false,
  }) =>
      Expanded(
        child: Container(
          height: layout.compact ? 88 : 102,
          margin:
              EdgeInsets.only(right: ultimo ? 0 : (layout.compact ? 7 : 14)),
          padding: EdgeInsets.all(layout.compact ? 10 : 16),
          decoration: BoxDecoration(
            color: fondo,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: fondo == context.hg.panel
                  ? Theme.of(context).colorScheme.outlineVariant
                  : Colors.transparent,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                titulo,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: layout.compact ? 12 : 13,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: context.hg.mutedText,
                ),
              ),
              SizedBox(height: layout.compact ? 7 : 10),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      valor,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: layout.compact ? 17 : 21,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        width: layout.compact ? 26 : 30,
                        height: layout.compact ? 26 : 30,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(icono,
                            size: layout.compact ? 15 : 17, color: color),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _tarjetasResumen(ReportResponsiveLayout layout) => Column(
        key: const ValueKey('report-kpis'),
        children: [
          Row(
            children: [
              _kpi(
                reportSummaryLabels[0],
                '\$${_historicalAggregates.historicalSales.toStringAsFixed(2)}',
                Icons.payments_outlined,
                _historicalSummaryColors.foreground,
                _historicalSummaryColors.background,
                layout: layout,
              ),
              _kpi(
                reportSummaryLabels[1],
                '\$${_historicalAggregates.totalReceivable.toStringAsFixed(2)}',
                Icons.account_balance_wallet_outlined,
                _historicalSummaryColors.foreground,
                _historicalSummaryColors.background,
                layout: layout,
              ),
              _kpi(
                reportSummaryLabels[2],
                '${_historicalAggregates.historicalNailPolish}',
                Icons.brush_outlined,
                _historicalSummaryColors.foreground,
                _historicalSummaryColors.background,
                layout: layout,
                ultimo: true,
              ),
            ],
          ),
          SizedBox(height: layout.compact ? 7 : 14),
          Row(
            children: [
              _kpi(
                reportSummaryLabels[3],
                '\$${_totalVentas.toStringAsFixed(2)}',
                Icons.payments_outlined,
                _monthlySummaryColors.foreground,
                _monthlySummaryColors.background,
                layout: layout,
              ),
              _kpi(
                reportSummaryLabels[4],
                '\$${_totalCobros.toStringAsFixed(2)}',
                Icons.check_circle_outline,
                _monthlySummaryColors.foreground,
                _monthlySummaryColors.background,
                layout: layout,
              ),
              _kpi(
                reportSummaryLabels[5],
                '\$${_totalPorCobrar.toStringAsFixed(2)}',
                Icons.schedule,
                _monthlySummaryColors.foreground,
                _monthlySummaryColors.background,
                layout: layout,
                ultimo: true,
              ),
            ],
          ),
        ],
      );

  Widget _encabezadoPagina(ReportResponsiveLayout layout) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final title = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reporte de ventas',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Registro mensual de facturas, abonos y saldos por cliente',
                    style:
                        TextStyle(fontSize: 12.5, color: context.hg.mutedText),
                  ),
                ],
              );
              final controls = Wrap(
                alignment: WrapAlignment.end,
                spacing: layout.compact ? 6 : 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _nuevoReporte,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.calendar_month_outlined, size: 18),
                    label: const Text('Nuevo mes'),
                  ),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Switch(
                      value: _mostrarResumen,
                      onChanged: _setMostrarResumen,
                    ),
                    Text(_mostrarResumen
                        ? 'Ocultar resumen'
                        : 'Mostrar resumen'),
                  ]),
                  OutlinedButton.icon(
                    onPressed: _abrirCargaFacturas,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.upload_file, size: 18),
                    label: Text('Subir facturas (${_facturas.cantidad})'),
                  ),
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _reportes.reportes.isEmpty
                          ? null
                          : _reportes.activo.id,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.calendar_month, size: 19),
                        isDense: true,
                      ),
                      items: _reportes.reportes
                          .map(
                            (r) => DropdownMenuItem(
                              value: r.id,
                              child: Text(
                                r.nombre,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (id) async {
                        if (id == null) return;
                        await _guardarProgreso();
                        _activarReporte(
                          _reportes.reportes.firstWhere((r) => r.id == id),
                        );
                      },
                    ),
                  ),
                ],
              );
              if (constraints.maxWidth >= 960) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: title),
                    const SizedBox(width: 12),
                    controls,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  const SizedBox(height: 10),
                  Align(alignment: Alignment.centerRight, child: controls),
                ],
              );
            },
          ),
        ],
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

  Widget _barraSuperior() => Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        decoration: const BoxDecoration(
          gradient:
              LinearGradient(colors: [Color(0xFF591530), Color(0xFF3D1A4A)]),
        ),
        child: Row(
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
            const SizedBox(width: 20),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _pestana(
                      'Reporte de ventas',
                      _destination == ReportDestination.sales,
                      _mostrarReporteVentas,
                    ),
                    _pestana(
                      'Búsqueda general',
                      _vistaBusquedaGeneral,
                      () => _navigate(ReportDestination.globalSearch),
                    ),
                    _pestana(
                      'Reporte de Cobros Mensuales',
                      _vistaCobrosMensuales,
                      () => _navigate(ReportDestination.monthlyCollections),
                    ),
                    _pestana(
                      'Clientes',
                      _vistaClientes,
                      _mostrarClientes,
                    ),
                    _pestana(
                      'Catálogos',
                      _vistaCatalogos,
                      () => _navigate(ReportDestination.catalogs),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Calendario de cobros',
              onPressed: _abrirRecordatorios,
              style: IconButton.styleFrom(
                backgroundColor: _vistaCalendario
                    ? Colors.white.withValues(alpha: .18)
                    : null,
              ),
              icon: Icon(
                Icons.calendar_month_outlined,
                color: _vistaCalendario ? Colors.white : Colors.white70,
              ),
            ),
            IconButton(
              tooltip: 'Actualizar datos',
              onPressed: _actualizando ? null : _actualizarDesdeSupabase,
              icon: _actualizando
                  ? const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh, color: Colors.white70),
            ),
            IconButton(
              tooltip: widget.modoOscuro ? 'Modo claro' : 'Modo oscuro',
              onPressed: widget.onCambiarTema,
              icon: Icon(
                widget.modoOscuro
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                color: Colors.white70,
              ),
            ),
            IconButton(
              tooltip: 'Cerrar sesión',
              onPressed: widget.onCerrarSesion,
              icon: const Icon(Icons.logout, color: Colors.white70),
            ),
          ],
        ),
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
    final brightness = Theme.of(context).brightness;
    final statusColor = fila.anulada
        ? context.hg.danger
        : fila.pagada
            ? context.hg.positive
            : fila.abonoParcial
                ? context.hg.warning
                : null;
    final statusBorderColor = fila.anulada
        ? const Color(0xFFFF1744)
        : fila.pagada
            ? const Color(0xFF00E676)
            : fila.abonoParcial
                ? brightness == Brightness.dark
                    ? const Color(0xFFFFFF00)
                    : const Color(0xFFFFC400)
                : Theme.of(context).colorScheme.outlineVariant;
    return Container(
      decoration: BoxDecoration(
        color: statusColor?.withValues(
              alpha: brightness == Brightness.dark ? .28 : .24,
            ) ??
            context.hg.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: statusBorderColor,
          width: statusColor == null ? 1 : 1.4,
        ),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: fila.referencia.trim().isEmpty
                ? null
                : () => _abrirDetalleFactura(fila),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${fila.numero}',
                      style: TextStyle(
                        color: context.hg.plum,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fila.cliente,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Semantics(
                          button: true,
                          label: 'Abrir detalle de factura',
                          child: InkWell(
                            key: ValueKey(
                              'mobile-invoice-reference-${fila.numero}',
                            ),
                            borderRadius: BorderRadius.circular(6),
                            onTap: fila.referencia.trim().isEmpty
                                ? null
                                : () => _abrirDetalleFactura(fila),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 40),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  [
                                    if (fila.referencia.isNotEmpty)
                                      'Ref. ${visibleTableReference(fila.referencia)}',
                                    if (fila.numeroFactura.isNotEmpty)
                                      fila.numeroFactura,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.hg.mutedText,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        fila.anulada
                            ? 'ANULADA'
                            : '\$${fila.saldo.toStringAsFixed(2)}',
                        style: TextStyle(
                          color: context.hg.burgundy,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'saldo',
                        style: TextStyle(
                          color: context.hg.mutedText,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right,
                    size: 22,
                    color: context.hg.mutedText,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _listaMovil() {
    final filas = _filasVisibles.map((item) => item.value).toList();
    if (filas.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('No hay registros para mostrar.')),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      sliver: SliverList.separated(
        itemCount: filas.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, indice) => _tarjetaFilaMovil(filas[indice]),
      ),
    );
  }

  Widget _filtroEstadoMovil() => DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _filtroEstado,
        decoration: InputDecoration(
          labelText: 'Estado',
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(999)),
        ),
        items: const [
          DropdownMenuItem(value: 'todos', child: Text('Todos')),
          DropdownMenuItem(value: 'pagados', child: Text('Pagados')),
          DropdownMenuItem(value: 'pendientes', child: Text('Pendientes')),
          DropdownMenuItem(value: 'anuladas', child: Text('Anuladas')),
        ],
        onChanged: (v) =>
            _actualizarFiltros(() => _filtroEstado = v ?? 'todos'),
      );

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
          const DropdownMenuItem(
            value: _ReporteScreenState._opcionAnulada,
            child: Text(_ReporteScreenState._opcionAnulada),
          ),
          ..._vendedores.vendedores.map(
            (v) => DropdownMenuItem(value: v.etiqueta, child: Text(v.etiqueta)),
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

  Widget _controlesMoviles() => Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: context.hg.panel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A3D1A4A),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: _campoBusquedaMovil(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _filtroVendedorMovil()),
              const SizedBox(width: 8),
              Expanded(child: _filtroEstadoMovil()),
            ],
          ),
          const SizedBox(height: 8),
          _filtroPlazoWidget(),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _guardarResumenMensual,
                  style: _estiloAccionMovil,
                  icon: const Icon(Icons.analytics_outlined, size: 17),
                  label: const Text('Reporte mensual'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _limpiarFiltros,
              icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
              label: const Text('Limpiar filtros y orden'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _eliminarReporteCliente,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.hg.plum,
                backgroundColor: context.hg.panel,
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              icon: const Icon(Icons.person_remove_outlined, size: 17),
              label: const Text('Eliminar cliente'),
            ),
          ),
        ],
      );

  ButtonStyle get _estiloAccionMovil => FilledButton.styleFrom(
        foregroundColor: context.hg.plum,
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      );

  Widget _kpiMovil(
    String titulo,
    String valor,
    IconData icono,
    Color color, {
    Color? fondo,
  }) {
    final colorFondo = fondo ?? context.hg.panel;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: fondo == null
              ? Theme.of(context).colorScheme.outlineVariant
              : Colors.transparent,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titulo,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.hg.mutedText,
              fontSize: 12,
              height: 1.15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 25),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      valor,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: color,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icono, size: 13, color: color),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resumenMovil() => LayoutBuilder(
        builder: (context, constraints) => GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.35,
          children: [
            _kpiMovil(
              reportSummaryLabels[0],
              '\$${_historicalAggregates.historicalSales.toStringAsFixed(2)}',
              Icons.payments_outlined,
              _historicalSummaryColors.foreground,
              fondo: _historicalSummaryColors.background,
            ),
            _kpiMovil(
              reportSummaryLabels[1],
              '\$${_historicalAggregates.totalReceivable.toStringAsFixed(2)}',
              Icons.account_balance_wallet_outlined,
              _historicalSummaryColors.foreground,
              fondo: _historicalSummaryColors.background,
            ),
            _kpiMovil(
              reportSummaryLabels[2],
              '${_historicalAggregates.historicalNailPolish}',
              Icons.brush_outlined,
              _historicalSummaryColors.foreground,
              fondo: _historicalSummaryColors.background,
            ),
            _kpiMovil(
              reportSummaryLabels[3],
              '\$${_totalVentas.toStringAsFixed(2)}',
              Icons.payments_outlined,
              _monthlySummaryColors.foreground,
              fondo: _monthlySummaryColors.background,
            ),
            _kpiMovil(
              reportSummaryLabels[4],
              '\$${_totalCobros.toStringAsFixed(2)}',
              Icons.check_circle_outline,
              _monthlySummaryColors.foreground,
              fondo: _monthlySummaryColors.background,
            ),
            _kpiMovil(
              reportSummaryLabels[5],
              '\$${_totalPorCobrar.toStringAsFixed(2)}',
              Icons.schedule,
              _monthlySummaryColors.foreground,
              fondo: _monthlySummaryColors.background,
            ),
          ],
        ),
      );

  Widget _encabezadoMovil() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reporte de ventas',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            'Facturas, abonos y saldos por cliente',
            style: TextStyle(color: context.hg.mutedText, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 298),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _reportes.reportes.isEmpty
                          ? null
                          : _reportes.activo.id,
                      decoration: const InputDecoration(
                        prefixIcon:
                            Icon(Icons.calendar_month_outlined, size: 17),
                        prefixIconConstraints: BoxConstraints(minWidth: 34),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                        isDense: true,
                      ),
                      items: _reportes.reportes
                          .map((r) => DropdownMenuItem(
                              value: r.id, child: Text(r.nombre)))
                          .toList(),
                      onChanged: (id) async {
                        if (id == null) return;
                        await _guardarProgreso();
                        _activarReporte(
                            _reportes.reportes.firstWhere((r) => r.id == id));
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message:
                        _mostrarResumen ? 'Ocultar resumen' : 'Mostrar resumen',
                    child: Switch(
                      value: _mostrarResumen,
                      onChanged: _setMostrarResumen,
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: _nuevoReporte,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Tooltip(
                      message: 'Nuevo mes',
                      child: Icon(Icons.add_box_outlined, size: 19),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: _abrirCargaFacturas,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Tooltip(
                      message: 'Subir facturas',
                      child: Icon(Icons.upload_file, size: 19),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _vistaMovil() => PopScope(
      canPop: isPrimaryReportDestination(_destination),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goBack();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: isPrimaryReportDestination(_destination)
              ? null
              : IconButton(
                  tooltip: 'Atrás',
                  onPressed: _goBack,
                  icon: const Icon(Icons.arrow_back),
                ),
          foregroundColor: Colors.white,
          flexibleSpace: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFF591530), Color(0xFF3D1A4A)],
              ),
            ),
          ),
          titleSpacing: 16,
          title: ReportLogoMenu(
            compact: true,
            destination: _destination,
            onSelected: (destination) {
              if (destination == ReportDestination.sellers) {
                _gestionarVendedores();
              } else {
                _navigate(destination);
              }
            },
          ),
          actions: [
            PopupMenuButton<String>(
              tooltip: 'Abrir menú',
              icon: const Icon(Icons.menu),
              onSelected: (value) async {
                switch (value) {
                  case 'collections':
                    _navigate(ReportDestination.monthlyCollections);
                  case 'catalogs':
                    _navigate(ReportDestination.catalogs);
                  case 'notifications':
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const PaymentRemindersScreen()));
                  case 'updates':
                    await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => UpdatesScreen()));
                  case 'refresh':
                    await _actualizarDesdeSupabase();
                  case 'theme':
                    widget.onCambiarTema?.call();
                  case 'logout':
                    widget.onCerrarSesion?.call();
                }
              },
              itemBuilder: (_) => [
                CheckedPopupMenuItem(
                    value: 'collections',
                    checked: _vistaCobrosMensuales,
                    child: const ListTile(
                        leading: Icon(Icons.payments_outlined),
                        title: Text('Cobros mensuales'))),
                CheckedPopupMenuItem(
                    value: 'catalogs',
                    checked: _vistaCatalogos,
                    child: const ListTile(
                        leading: Icon(Icons.auto_stories_outlined),
                        title: Text('Catálogos'))),
                const PopupMenuDivider(),
                const PopupMenuItem(
                    value: 'notifications',
                    child: ListTile(
                        leading: Icon(Icons.notifications_outlined),
                        title: Text('Notificaciones'))),
                if (_esAndroid)
                  const PopupMenuItem(
                      value: 'updates',
                      child: ListTile(
                          leading: Icon(Icons.system_update_outlined),
                          title: Text('Updates'))),
                const PopupMenuItem(
                    value: 'refresh',
                    child: ListTile(
                        leading: Icon(Icons.refresh),
                        title: Text('Actualizar datos'))),
                PopupMenuItem(
                    value: 'theme',
                    child: ListTile(
                        leading: Icon(widget.modoOscuro
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined),
                        title: const Text('Cambiar tema'))),
                const PopupMenuItem(
                    value: 'logout',
                    child: ListTile(
                        leading: Icon(Icons.logout),
                        title: Text('Cerrar sesión'))),
              ],
            ),
            const SizedBox(width: 8),
          ],
        ),
        floatingActionButton: _vistaCobrosMensuales ||
                _vistaEstadisticas ||
                _vistaVendedores ||
                _vistaClientes ||
                _vistaBusquedaGeneral ||
                _vistaCalendario ||
                _vistaCargaFacturas ||
                _vistaCatalogos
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
        bottomNavigationBar: mobileNavigationIndex(_destination) == null
            ? null
            : NavigationBar(
                height: 68,
                selectedIndex: mobileNavigationIndex(_destination)!,
                indicatorColor:
                    Theme.of(context).colorScheme.secondaryContainer,
                onDestinationSelected: (index) =>
                    _navigate(destinationForMobileIndex(index)),
                destinations: mobileReportNavigationDestinations,
              ),
        body: _vistaCatalogos
            ? const SafeArea(child: CatalogsScreen())
            : _vistaCalendario
                ? PaymentCalendarView(
                    key: ValueKey(widget.calendarRequestId),
                    initialMonth: widget.initialCalendarDate,
                    initialDate: widget.initialCalendarDate,
                    onPaymentPersisted: _actualizarConsumidoresDeAbonos,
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
                                    ? const SafeArea(
                                        child: EstadisticasScreen())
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
                                                      const SizedBox(
                                                          height: 14),
                                                      if (_mostrarResumen) ...[
                                                        _resumenMovil(),
                                                        const SizedBox(
                                                            height: 14),
                                                      ],
                                                      _controlesMoviles(),
                                                      const SizedBox(
                                                          height: 16),
                                                      Row(
                                                        children: [
                                                          Text(
                                                            'Clientes',
                                                            style: TextStyle(
                                                              color: context
                                                                  .hg.plum,
                                                              fontSize: 13,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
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
                                                        const SizedBox(
                                                            height: 4),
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
                                                SliverToBoxAdapter(
                                                  child: Padding(
                                                    padding: const EdgeInsets
                                                        .fromLTRB(
                                                        14, 4, 14, 110),
                                                    child: Column(
                                                      children: [
                                                        SizedBox(
                                                          width:
                                                              double.infinity,
                                                          child:
                                                              FilledButton.icon(
                                                            onPressed:
                                                                _reiniciar,
                                                            style: FilledButton
                                                                .styleFrom(
                                                              backgroundColor:
                                                                  context.hg
                                                                      .danger,
                                                              foregroundColor:
                                                                  Colors.white,
                                                              padding:
                                                                  const EdgeInsets
                                                                      .all(13),
                                                              shape:
                                                                  RoundedRectangleBorder(
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            12),
                                                              ),
                                                            ),
                                                            icon: const Icon(
                                                                Icons
                                                                    .delete_outline,
                                                                size: 18),
                                                            label: const Text(
                                                                'Eliminar reporte'),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
      ));
}
