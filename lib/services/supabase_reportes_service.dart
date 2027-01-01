import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/factura.dart';
import '../models/fila_venta.dart';
import '../models/billing_customer.dart';
import 'request_id.dart';
import 'invoice_batch_importer.dart';
import 'invoice_sequence_checker.dart';
import 'offline_confirmed_cache.dart';
import 'offline_database.dart';

bool _esAbonoCanonico(Abono payment) =>
    payment.valor != 0 ||
    payment.numeroRecibo != null ||
    payment.comentario.trim().isNotEmpty ||
    payment.metodoPago != null ||
    payment.numeroCheque != null ||
    payment.bancoEmisorCheque != null;

bool abonoEliminadoEnSnapshotCanonico({
  required List<Abono> antes,
  required List<Abono> despues,
  required int indice,
}) {
  if (indice < 0 ||
      indice >= antes.length ||
      despues.length != antes.length - 1) {
    return false;
  }
  final esperado = <Abono>[
    ...antes.take(indice),
    ...antes.skip(indice + 1),
  ];
  if (esperado.length != despues.length) return false;
  for (var i = 0; i < esperado.length; i++) {
    if (!_abonosIguales(esperado[i], despues[i])) return false;
  }
  return true;
}

bool _abonosIguales(Abono left, Abono right) =>
    left.valor == right.valor &&
    left.numeroRecibo == right.numeroRecibo &&
    left.comentario.trim() == right.comentario.trim() &&
    _fechaAbono(left.fecha) == _fechaAbono(right.fecha) &&
    left.metodoPago == right.metodoPago &&
    left.numeroCheque == right.numeroCheque &&
    left.bancoEmisorCheque == right.bancoEmisorCheque &&
    _fechaAbono(left.fechaCheque) == _fechaAbono(right.fechaCheque);

String? _fechaAbono(DateTime? value) =>
    value?.toIso8601String().substring(0, 10);

bool abonoCoincideCanonico(Abono actual, Abono esperado) =>
    actual.valor == esperado.valor &&
    actual.numeroRecibo == esperado.numeroRecibo &&
    actual.comentario.trim() == esperado.comentario.trim() &&
    _fechaAbono(actual.fecha) == _fechaAbono(esperado.fecha) &&
    actual.metodoPago == esperado.metodoPago &&
    actual.numeroCheque == esperado.numeroCheque &&
    actual.bancoEmisorCheque == esperado.bancoEmisorCheque &&
    _fechaAbono(actual.fechaCheque) == _fechaAbono(esperado.fechaCheque);

class ReportPaymentConflictException implements Exception {
  const ReportPaymentConflictException({required this.snapshot, this.cause});

  final FilaVenta snapshot;
  final PostgrestException? cause;

  @override
  String toString() => cause?.toString() ?? 'payment_conflict';
}

Map<String, dynamic> construirParametrosGuardarFila({
  required FilaVenta fila,
  required String mesReporte,
  required String requestId,
  DateTime? invoiceDate,
}) {
  // The model always has two empty payment controls for the UI. They are not
  // payments and must reach PostgreSQL as three genuinely empty arrays.
  final payments = fila.abonos.where(
    esAbonoCanonico,
  );

  return {
    'p_request_id': requestId,
    'p_row_number': fila.numero,
    'p_report_name': mesReporte,
    'p_ref_fact': fila.referencia.trim(),
    'p_invoice_number': fila.numeroFactura.trim(),
    'p_cliente': fila.cliente,
    'p_commercial_name': fila.nombreComercial,
    'p_invoice_date': invoiceDate?.toIso8601String().substring(0, 10),
    'p_sale': fila.venta,
    'p_seller': vendedorPersistible(fila.vendedor),
    'p_nail_polish': fila.esmalte,
    'p_payments': payments.map((item) => item.valor).toList(),
    'p_payment_receipts': payments.map((item) => item.numeroRecibo).toList(),
    'p_payment_comments': payments
        .map((item) =>
            item.comentario.trim().isEmpty ? null : item.comentario.trim())
        .toList(),
    'p_payment_methods': payments.map((item) => item.metodoPago).toList(),
    'p_check_numbers':
        payments.map((item) => _numeroChequePersistible(item)).toList(),
    'p_payment_banks': payments.map((item) => _bancoPersistible(item)).toList(),
  };
}

Map<String, dynamic> construirParametrosEliminarAbono({
  required FilaVenta fila,
  required String mesReporte,
  required int indice,
  required Abono esperado,
  required String requestId,
}) =>
    {
      'p_request_id': requestId,
      'p_ref_fact': fila.referencia.trim(),
      'p_row_number': fila.numero,
      'p_report_name': mesReporte,
      'p_payment_index': indice,
      'p_expected_amount': esperado.valor,
      'p_expected_receipt': esperado.numeroRecibo,
      'p_expected_comment': esperado.comentario.trim(),
      'p_expected_date': esperado.fecha?.toIso8601String().substring(0, 10),
      'p_expected_method': esperado.metodoPago,
      'p_expected_check_number': _numeroChequePersistible(esperado),
      'p_expected_bank': esperado.bancoEmisorCheque,
    };

Map<String, dynamic> construirParametrosGuardarAbono({
  required FilaVenta fila,
  required String mesReporte,
  required int indice,
  required Abono anterior,
  required Abono nuevo,
  required bool esNuevo,
  required String requestId,
}) =>
    {
      'p_request_id': requestId,
      'p_ref_fact': fila.referencia.trim(),
      'p_row_number': fila.numero,
      'p_report_name': mesReporte,
      'p_payment_index': indice,
      'p_is_new': esNuevo,
      'p_expected_amount': esNuevo ? null : anterior.valor,
      'p_expected_receipt': esNuevo ? null : anterior.numeroRecibo,
      'p_expected_comment': esNuevo ? null : anterior.comentario.trim(),
      'p_expected_date':
          esNuevo ? null : anterior.fecha?.toIso8601String().substring(0, 10),
      'p_expected_method': esNuevo ? null : anterior.metodoPago,
      'p_expected_check_number':
          esNuevo ? null : _numeroChequePersistible(anterior),
      'p_expected_bank': esNuevo ? null : anterior.bancoEmisorCheque,
      'p_new_amount': nuevo.valor,
      'p_new_receipt': nuevo.numeroRecibo,
      'p_new_comment':
          nuevo.comentario.trim().isEmpty ? null : nuevo.comentario.trim(),
      'p_new_date': nuevo.fecha?.toIso8601String().substring(0, 10),
      'p_new_method': nuevo.metodoPago,
      'p_new_check_number': _numeroChequePersistible(nuevo),
      'p_new_bank': _bancoPersistible(nuevo),
    };

String? _numeroChequePersistible(Abono payment) {
  if (payment.metodoPago != 'cheque') return null;
  final value = payment.numeroCheque?.trim();
  return value == null || value.isEmpty ? null : value;
}

String? _bancoPersistible(Abono payment) {
  if (payment.metodoPago != 'cheque') return null;
  final value = payment.bancoEmisorCheque?.trim();
  return bancosEmisoresCheque.any((bank) => bank.id == value) ? value : null;
}

String? _numeroChequeAt(List values, int index, String? method) {
  if (method != 'cheque' || index >= values.length || values[index] == null) {
    return null;
  }
  final value = values[index].toString().trim();
  return value.isEmpty ? null : value;
}

Map<String, dynamic> construirParametrosImportarFacturas({
  Iterable<Factura>? facturas,
  Iterable<FacturaAsignada>? facturasAsignadas,
  required int anio,
  required int mes,
  required String requestId,
}) {
  final assigned = facturasAsignadas?.toList()
    ?..sort((a, b) =>
        compareInvoiceReferences(a.factura.secuencial, b.factura.secuencial));
  final plain = facturas?.toList()
    ?..sort((a, b) => compareInvoiceReferences(a.secuencial, b.secuencial));
  return {
    'p_request_id': requestId,
    'p_year': anio,
    'p_month': mes,
    'p_invoices': assigned != null
        ? assigned
            .map((item) => _facturaJson(item.factura,
                // Cancellation has no seller. For normal invoices this is
                // already the canonical code held by FacturaAsignada.
                vendedor:
                    item.cancellation == null ? item.vendedor.trim() : null,
                paymentTermDays: item.paymentTermDays,
                esmaltes: item.esmaltes,
                payment: item.pago,
                cancellation: item.cancellation))
            .toList()
        : plain!.map(_facturaJson).toList(),
  };
}

void verificarVendedoresPersistidos({
  required Iterable<FacturaAsignada> esperadas,
  required Iterable<Map<String, dynamic>> persistidas,
}) {
  final rows = persistidas.toList(growable: false);
  final actual = <String, String>{
    for (final row in rows)
      row['ref_fact']?.toString().trim() ?? '':
          row['vendedor']?.toString().trim() ?? '',
  };
  for (final item in esperadas) {
    final reference = item.factura.secuencial.trim();
    if (actual[reference] != item.vendedor.trim()) {
      throw StateError(
          'Supabase no confirmó el vendedor de la factura $reference.');
    }
    final payment = item.pago;
    if (payment == null) continue;
    final row = rows.cast<Map<String, dynamic>?>().firstWhere(
          (candidate) => candidate?['ref_fact']?.toString().trim() == reference,
          orElse: () => null,
        );
    final amounts = row?['abonos'] as List? ?? const [];
    final receipts = row?['numeros_recibo'] as List? ?? const [];
    final comments = row?['comentarios_abonos'] as List? ?? const [];
    final persistedReceipt = receipts.length == 1 && receipts.single != null
        ? int.tryParse(receipts.single.toString())
        : null;
    final persistedComment =
        comments.length == 1 ? comments.single?.toString() ?? '' : '';
    if (amounts.length != 1 ||
        receipts.length != 1 ||
        comments.length != 1 ||
        ((amounts.single as num?)?.toDouble() ?? 0) != payment.valor ||
        persistedReceipt != payment.numeroRecibo ||
        persistedComment != payment.comentario.trim()) {
      throw StateError(
          'Supabase no confirmó el pago de la factura $reference.');
    }
  }
}

void validarFacturasAsignadasParaImportacion(
    Iterable<FacturaAsignada> facturas) {
  final invalid = <String>[];
  for (final item in facturas) {
    final seller = item.vendedor.trim();
    final invalidSeller = item.cancellation == null &&
        (seller.isEmpty ||
            seller.contains(' - ') ||
            {
              'ESCOGER',
              'ESCOG',
              'SELECCIONAR',
              'VENDEDOR OBLIGATORIO',
            }.contains(seller.toUpperCase()) ||
            esVendedorAnulado(seller));
    if (invalidSeller || parseInvoiceDate(item.factura.fecha) == null) {
      invalid.add(item.factura.secuencial.trim());
    }
  }
  if (invalid.isNotEmpty) {
    throw FormatException(
        'Facturas con vendedor o fecha inválidos: ${invalid.join(', ')}');
  }
  for (final item in facturas) {
    if ((item.vendedor.trim().isEmpty && item.cancellation == null) ||
        (item.cancellation == null &&
            (item.vendedor.contains(' - ') ||
                esVendedorAnulado(item.vendedor))) ||
        parseInvoiceDate(item.factura.fecha) == null) {
      throw const FormatException('Factura o vendedor inválido.');
    }
    final payment = item.pago;
    if (payment != null &&
        (item.cancellation != null ||
            esVendedorAnulado(item.vendedor) ||
            (payment.valor - item.factura.total).abs() > .005)) {
      throw const FormatException(
          'El pago completo es inválido para la factura.');
    }
  }
}

/// Validates the complete batch against the current Supabase seller catalog.
/// This runs before the RPC so one invalid reference cannot create a partial
/// import. Values are compared as codes only; labels are never accepted here.
void validarVendedoresContraCatalogo({
  required Iterable<FacturaAsignada> facturas,
  required Iterable<String> codigosCatalogo,
}) {
  final catalog = codigosCatalogo
      .map((code) => code.trim().toUpperCase())
      .where((code) => code.isNotEmpty)
      .toSet();
  final invalid = facturas
      .where((item) =>
          item.cancellation == null &&
          !catalog.contains(item.vendedor.trim().toUpperCase()))
      .map((item) =>
          '${item.factura.secuencial.trim()}: ${item.vendedor.trim()}')
      .toList(growable: false);
  if (invalid.isNotEmpty) {
    throw FormatException(
        'Vendedores inválidos; no se importó el lote: ${invalid.join('; ')}');
  }
}

Map<String, dynamic> _facturaJson(Factura factura,
        {String? vendedor,
        int? esmaltes,
        int? paymentTermDays,
        Abono? payment,
        InvoiceCancellation? cancellation}) =>
    {
      'ref_fact': factura.secuencial.trim(),
      'nro_fact': factura.secuencial.trim(),
      'cliente': factura.cliente.trim(),
      'nombre_comercial': factura.nombreComercial.trim(),
      'fecha':
          parseInvoiceDate(factura.fecha)?.toIso8601String().substring(0, 10),
      'venta': factura.total,
      if (esmaltes != null) 'esmaltes': esmaltes,
      'identificacion_comprador': factura.identificacionComprador.trim(),
      'tipo_identificacion_comprador':
          factura.tipoIdentificacionComprador.trim(),
      'direccion_comprador': factura.direccionComprador.trim(),
      'telefono_comprador': factura.telefonoComprador.trim(),
      'correo_comprador': factura.correoComprador.trim(),
      if (vendedor != null) 'vendedor': vendedor,
      if (cancellation != null) ...{
        'operational_status': switch (cancellation.status) {
          InvoiceOperationalStatus.cancelled => 'cancelled',
          InvoiceOperationalStatus.pendingVerification =>
            'pending_verification',
          InvoiceOperationalStatus.normal => 'normal',
        },
        if (cancellation.method != null)
          'cancellation_method':
              cancellation.method == InvoiceCancellationMethod.sri
                  ? 'sri'
                  : 'credit_note',
        if (cancellation.confirmedAt != null)
          'cancellation_confirmed_at':
              cancellation.confirmedAt!.toIso8601String().substring(0, 10),
        if (cancellation.creditNoteNumber?.trim().isNotEmpty == true)
          'credit_note_number': cancellation.creditNoteNumber!.trim(),
        if (cancellation.comment?.trim().isNotEmpty == true)
          'cancellation_comment': cancellation.comment!.trim(),
      },
      if (paymentTermDays != null) 'payment_term_days': paymentTermDays,
      if (payment != null) ...{
        'abonos': [payment.valor],
        'numeros_recibo': [payment.numeroRecibo],
        'comentarios_abonos': [
          payment.comentario.trim().isEmpty ? null : payment.comentario.trim(),
        ],
        'metodos_pago_abonos': [payment.metodoPago],
        'numeros_cheque_abonos': [_numeroChequePersistible(payment)],
        'bancos_emisores_abonos': [_bancoPersistible(payment)],
      },
    };

class CobroMensual {
  const CobroMensual({
    required this.anio,
    required this.mes,
    required this.valorPorCobrar,
  });

  final int anio;
  final int mes;
  final double valorPorCobrar;

  String get id => '$anio-${mes.toString().padLeft(2, '0')}';
  String get nombre => '${const [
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
        'Diciembre'
      ][mes - 1]} $anio';
}

class ReportAggregates {
  const ReportAggregates({
    required this.historicalNailPolish,
    required this.historicalSales,
    required this.totalReceivable,
  });

  const ReportAggregates.empty()
      : historicalNailPolish = 0,
        historicalSales = 0,
        totalReceivable = 0;

  final int historicalNailPolish;
  final double historicalSales;
  final double totalReceivable;

  factory ReportAggregates.fromJson(Map<String, dynamic> json) =>
      ReportAggregates(
        historicalNailPolish:
            (json['historical_nail_polish'] as num?)?.toInt() ?? 0,
        historicalSales: (json['historical_sales'] as num?)?.toDouble() ?? 0,
        totalReceivable: (json['total_receivable'] as num?)?.toDouble() ?? 0,
      );
}

class VentaMensual {
  const VentaMensual({
    required this.anio,
    required this.mes,
    required this.valorVentas,
    required this.valorPorCobrar,
  });

  final int anio;
  final int mes;
  final double valorVentas;
  final double valorPorCobrar;

  String get id => '$anio-${mes.toString().padLeft(2, '0')}';
  String get nombre => _nombreMes(mes, anio);
}

class ReportesMensualesResumen {
  const ReportesMensualesResumen({
    required this.totalVentas,
    required this.totalPorCobrar,
    required this.meses,
    required this.facturasImplicadas,
  });

  const ReportesMensualesResumen.empty()
      : totalVentas = 0,
        totalPorCobrar = 0,
        meses = const [],
        facturasImplicadas = 0;

  final double totalVentas;
  final double totalPorCobrar;
  final List<VentaMensual> meses;
  final int facturasImplicadas;

  VentaMensual? paraPeriodo(int anio, int mes) {
    for (final mensual in meses) {
      if (mensual.anio == anio && mensual.mes == mes) return mensual;
    }
    return null;
  }

  factory ReportesMensualesResumen.fromJson(Map<String, dynamic> json) {
    final rawMonths = json['months'] as List? ?? const [];
    return ReportesMensualesResumen(
      totalVentas: _money(json['total_sales']),
      totalPorCobrar: _money(json['total_receivable']),
      facturasImplicadas: (json['invoice_count'] as num?)?.toInt() ?? 0,
      meses: rawMonths.whereType<Map>().map((month) {
        final row = Map<String, dynamic>.from(month);
        return VentaMensual(
          anio: (row['year'] as num).toInt(),
          mes: (row['month'] as num).toInt(),
          valorVentas: _money(row['sales']),
          valorPorCobrar: _money(row['receivable']),
        );
      }).toList(growable: false),
    );
  }
}

double _money(Object? value) {
  final amount = (value as num?)?.toDouble() ?? 0;
  return (amount * 100).roundToDouble() / 100;
}

String _nombreMes(int mes, int anio) => '${const [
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
    ][mes - 1]} $anio';

ReportesMensualesResumen calcularReportesMensuales({
  required List<Map<String, dynamic>> meses,
  required List<Map<String, dynamic>> facturas,
  required List<Map<String, dynamic>> filas,
}) {
  final rowsByReference = <String, Map<String, dynamic>>{};
  for (final row in filas) {
    final reference = row['ref_fact']?.toString().trim() ?? '';
    if (reference.isEmpty) {
      continue;
    }
    final previous = rowsByReference[reference];
    if (previous == null ||
        _reportPeriodKey(row['mes_reporte']?.toString() ?? '') >
            _reportPeriodKey(previous['mes_reporte']?.toString() ?? '')) {
      rowsByReference[reference] = row;
    }
  }
  final grouped = <String, List<double>>{};
  var totalSales = 0.0;
  var totalReceivable = 0.0;
  for (final invoice in facturas) {
    final reference = invoice['ref_fact']?.toString().trim() ?? '';
    if (esAnulada(
      operationalStatus: invoice['operational_status']?.toString(),
    )) {
      continue;
    }
    final date = DateTime.tryParse(invoice['fecha']?.toString() ?? '');
    if (date == null) continue;
    final sale = _money(invoice['venta']);
    final payments = rowsByReference[reference]?['abonos'];
    final paid = payments is List
        ? payments.fold<double>(0, (sum, item) => sum + _money(item))
        : 0;
    final balance = (sale - paid).clamp(0, double.infinity).toDouble();
    final key = '${date.year}-${date.month.toString().padLeft(2, '0')}';
    final values = grouped.putIfAbsent(key, () => [0, 0]);
    values[0] += sale;
    values[1] += balance;
    totalSales += sale;
    totalReceivable += balance;
  }
  final keys = <String>{
    ...meses.map((m) =>
        '${(m['anio'] as num).toInt()}-${(m['mes'] as num).toInt().toString().padLeft(2, '0')}'),
    ...grouped.keys,
  }.toList()
    ..sort();
  return ReportesMensualesResumen(
    totalVentas: _money(totalSales),
    totalPorCobrar: _money(totalReceivable),
    facturasImplicadas: facturas
        .where((invoice) => !esAnulada(
            operationalStatus: invoice['operational_status']?.toString()))
        .length,
    meses: keys.map((key) {
      final parts = key.split('-');
      final year = int.parse(parts[0]);
      final month = int.parse(parts[1]);
      final values = grouped[key] ?? const [0.0, 0.0];
      return VentaMensual(
        anio: year,
        mes: month,
        valorVentas: _money(values[0]),
        valorPorCobrar: _money(values[1]),
      );
    }).toList(growable: false),
  );
}

int _reportPeriodKey(String value) {
  final parts = value.trim().split(RegExp(r'\s+'));
  if (parts.length != 2) return 0;
  const months = <String, int>{
    'enero': 1,
    'febrero': 2,
    'marzo': 3,
    'abril': 4,
    'mayo': 5,
    'junio': 6,
    'julio': 7,
    'agosto': 8,
    'septiembre': 9,
    'octubre': 10,
    'noviembre': 11,
    'diciembre': 12,
  };
  final month = months[parts[0].toLowerCase()];
  final year = int.tryParse(parts[1]);
  return month == null || year == null ? 0 : year * 100 + month;
}

List<CobroMensual> calcularCobrosMensuales({
  required List<Map<String, dynamic>> reportes,
  required List<Map<String, dynamic>> filas,
  required List<Map<String, dynamic>> facturas,
}) {
  final ventasPorReferencia = <String, double>{
    for (final factura in facturas)
      factura['ref_fact']?.toString().trim() ?? '':
          (factura['venta'] as num?)?.toDouble() ?? 0,
  };
  final cancelledReferences = facturas
      .where(
          (factura) => factura['operational_status']?.toString() == 'cancelled')
      .map((factura) => factura['ref_fact']?.toString().trim() ?? '')
      .where((reference) => reference.isNotEmpty)
      .toSet();
  final filasUnicas = <String, Map<String, dynamic>>{};
  for (final dato in filas) {
    final nombreReporte = dato['mes_reporte']?.toString() ?? '';
    final referencia = dato['ref_fact']?.toString().trim() ?? '';
    if (nombreReporte.isEmpty || referencia.isEmpty) continue;
    if (cancelledReferences.contains(referencia)) continue;
    final key = '$nombreReporte::$referencia';
    final anterior = filasUnicas[key];
    if (anterior == null) {
      filasUnicas[key] = dato;
    }
  }
  final saldosPorReporte = <String, double>{};
  for (final dato in filasUnicas.values) {
    final nombreReporte = dato['mes_reporte']?.toString() ?? '';
    final referencia = dato['ref_fact']?.toString().trim() ?? '';
    final abonos = dato['abonos'];
    final fila = FilaVenta(
      numero: 0,
      venta: ventasPorReferencia[referencia] ?? 0,
      abonos: abonos is List
          ? abonos
              .map((valor) => Abono(valor: (valor as num?)?.toDouble() ?? 0))
              .toList()
          : <Abono>[],
    );
    saldosPorReporte.update(
      nombreReporte,
      (total) => total + fila.saldo,
      ifAbsent: () => fila.saldo,
    );
  }
  return reportes.map((reporte) {
    final anio = (reporte['anio'] as num).toInt();
    final mes = (reporte['mes'] as num).toInt();
    final cobro = CobroMensual(anio: anio, mes: mes, valorPorCobrar: 0);
    return CobroMensual(
      anio: anio,
      mes: mes,
      valorPorCobrar: saldosPorReporte[cobro.nombre] ?? 0,
    );
  }).toList();
}

/// Une las filas operativas con su factura maestra sin depender del mes activo.
/// La clave compuesta evita duplicar una fila al reconstruir el consolidado.
List<FilaVenta> construirFilasConsolidadas({
  required List<Map<String, dynamic>> filas,
  required List<Map<String, dynamic>> facturas,
}) {
  final facturasPorRef = <String, Map<String, dynamic>>{
    for (final factura in facturas)
      factura['ref_fact']?.toString().trim() ?? '': factura,
  };
  final unicas = <String, FilaVenta>{};
  for (final dato in filas) {
    final referencia = dato['ref_fact']?.toString().trim() ?? '';
    if (referencia.isEmpty) continue;
    final factura = facturasPorRef[referencia];
    if (factura == null) continue;
    final abonos = dato['abonos'] is List ? dato['abonos'] as List : const [];
    final recibos = dato['numeros_recibo'] is List
        ? dato['numeros_recibo'] as List
        : const [];
    final comentarios = dato['comentarios_abonos'] is List
        ? dato['comentarios_abonos'] as List
        : const [];
    final fechas = dato['fechas_abonos'] is List
        ? dato['fechas_abonos'] as List
        : const [];
    final metodos = dato['metodos_pago_abonos'] is List
        ? dato['metodos_pago_abonos'] as List
        : const [];
    final numerosCheque = dato['numeros_cheque_abonos'] is List
        ? dato['numeros_cheque_abonos'] as List
        : const [];
    final bancos = dato['bancos_emisores_abonos'] is List
        ? dato['bancos_emisores_abonos'] as List
        : const [];
    final fechasCheque = dato['fechas_cheque_abonos'] is List
        ? dato['fechas_cheque_abonos'] as List
        : const [];
    final pagos = List<Abono>.generate(abonos.length, (indice) {
      final pago = Abono(
        valor: (abonos[indice] as num?)?.toDouble() ?? 0,
        numeroRecibo: indice < recibos.length && recibos[indice] != null
            ? int.tryParse(recibos[indice].toString())
            : null,
        comentario: indice < comentarios.length
            ? comentarios[indice]?.toString() ?? ''
            : '',
        metodoPago: indice < metodos.length &&
                metodosPagoPermitidos.contains(metodos[indice]?.toString())
            ? metodos[indice].toString()
            : null,
        numeroCheque: _numeroChequeAt(
          numerosCheque,
          indice,
          indice < metodos.length ? metodos[indice]?.toString() : null,
        ),
        bancoEmisorCheque: indice < bancos.length &&
                indice < metodos.length &&
                metodos[indice]?.toString() == 'cheque'
            ? bancos[indice]?.toString()
            : null,
        fechaCheque:
            indice < fechasCheque.length && fechasCheque[indice] != null
                ? DateTime.tryParse(fechasCheque[indice].toString())
                : null,
      );
      if (indice < fechas.length && fechas[indice] != null) {
        pago.fecha = DateTime.tryParse(fechas[indice].toString());
      }
      return pago;
    });
    while (pagos.length < 2) {
      pagos.add(Abono());
    }
    final numero = (dato['nro_fila'] as num?)?.toInt() ?? 0;
    final mes = dato['mes_reporte']?.toString() ?? '';
    unicas['$mes::$numero'] = FilaVenta(
      numero: numero,
      referencia: referencia,
      cliente: factura['cliente']?.toString() ?? '',
      nombreComercial: factura['nombre_comercial']?.toString() ?? '',
      fecha: factura['fecha']?.toString() ?? '',
      numeroFactura: factura['nro_fact']?.toString() ?? '',
      vendedor: dato['vendedor']?.toString() ?? '',
      esmalte: (dato['esmaltes'] as num?)?.toInt() ?? 0,
      venta: (factura['venta'] as num?)?.toDouble() ?? 0,
      paymentTermDays: _paymentTermFromInvoice(factura),
      customerId: _customerIdFromInvoice(factura),
      scheduledDate: DateTime.tryParse(
          (dato['fecha_programada'] ?? factura['fecha_programada'])
                  ?.toString() ??
              ''),
      operationalStatus: factura['operational_status']?.toString() ?? 'normal',
      abonos: pagos,
    );
  }
  final resultado = unicas.values.toList();
  // Preserve the stored reference but use numeric/natural order consistently.
  resultado
      .sort((a, b) => compareInvoiceReferences(a.referencia, b.referencia));
  return resultado;
}

int? _paymentTermFromInvoice(Map<String, dynamic> factura) {
  final relation = factura['invoice_payment_terms'];
  final term =
      relation is List ? (relation.isEmpty ? null : relation.first) : relation;
  if (term is! Map) return null;
  final customer = term['billing_customers'];
  return customer is Map
      ? (customer['payment_term_days'] as num?)?.toInt()
      : null;
}

String? _customerIdFromInvoice(Map<String, dynamic> factura) {
  final relation = factura['invoice_payment_terms'];
  final term =
      relation is List ? (relation.isEmpty ? null : relation.first) : relation;
  return term is Map ? term['customer_id']?.toString() : null;
}

class GlobalInvoiceRow {
  const GlobalInvoiceRow({
    required this.row,
    required this.reportMonth,
    this.paymentDate,
  });

  final FilaVenta row;
  final String reportMonth;
  final DateTime? paymentDate;
}

class InvoiceDetailSnapshot {
  const InvoiceDetailSnapshot({
    required this.invoice,
    required this.reportMonth,
    required this.overdue,
    this.scheduledDate,
    this.nextCollectionDate,
    this.scheduleSource,
    this.organizationId,
  });

  final FilaVenta invoice;
  final String reportMonth;
  final bool overdue;
  final DateTime? scheduledDate;
  final DateTime? nextCollectionDate;
  final String? scheduleSource;
  final String? organizationId;
}

InvoiceDetailSnapshot invoiceDetailSnapshotFromJson(Map<String, dynamic> data) {
  final row = globalInvoiceRowFromJson({
    ...data,
    'mes_reporte': data['report_month'],
    'nro_fila': data['row_number'],
    'ref_fact': data['reference'],
    'nro_fact': data['invoice_number'],
    'nombre_comercial': data['commercial_name'],
    'fecha': data['invoice_date'],
    'vendedor': data['seller'],
    'operational_status': data['operational_status'],
    'esmaltes': data['nail_polish'],
    'venta': data['sale'],
    'numeros_recibo': data['payment_receipts'],
    'comentarios_abonos': data['payment_comments'],
    'metodos_pago_abonos': data['payment_methods'],
    'numeros_cheque_abonos': data['check_numbers'],
    'bancos_emisores_abonos': data['payment_banks'],
    'fechas_cheque_abonos': data['check_dates'],
    'plazo_pago_dias': data['payment_term_days'],
    'fecha_programada': data['scheduled_date'],
  });
  final dates =
      data['payment_dates'] is List ? data['payment_dates'] as List : const [];
  for (var index = 0;
      index < row.row.abonos.length && index < dates.length;
      index++) {
    row.row.abonos[index].fecha =
        DateTime.tryParse(dates[index]?.toString() ?? '');
  }
  return InvoiceDetailSnapshot(
    invoice: row.row,
    reportMonth: row.reportMonth,
    overdue: data['overdue'] == true,
    scheduledDate: row.paymentDate,
    nextCollectionDate:
        DateTime.tryParse(data['next_collection_date']?.toString() ?? ''),
    scheduleSource: data['schedule_source']?.toString(),
    organizationId: data['organization_id']?.toString(),
  );
}

GlobalInvoiceRow globalInvoiceRowFromJson(Map<String, dynamic> data) {
  final amounts = data['abonos'] is List ? data['abonos'] as List : const [];
  final receipts = data['numeros_recibo'] is List
      ? data['numeros_recibo'] as List
      : const [];
  final comments = data['comentarios_abonos'] is List
      ? data['comentarios_abonos'] as List
      : const [];
  final dates = data['fechas_abonos'] is List
      ? data['fechas_abonos'] as List
      : (data['payment_dates'] is List
          ? data['payment_dates'] as List
          : const []);
  final methods = data['metodos_pago_abonos'] is List
      ? data['metodos_pago_abonos'] as List
      : (data['payment_methods'] is List
          ? data['payment_methods'] as List
          : const []);
  final checkNumbers = data['numeros_cheque_abonos'] is List
      ? data['numeros_cheque_abonos'] as List
      : const [];
  final bankIds = data['bancos_emisores_abonos'] is List
      ? data['bancos_emisores_abonos'] as List
      : const [];
  final checkDates = data['fechas_cheque_abonos'] is List
      ? data['fechas_cheque_abonos'] as List
      : (data['check_dates'] is List ? data['check_dates'] as List : const []);
  final payments = List<Abono>.generate(amounts.length, (index) {
    final payment = Abono(
      valor: (amounts[index] as num?)?.toDouble() ?? 0,
      numeroRecibo: index < receipts.length && receipts[index] != null
          ? int.tryParse(receipts[index].toString())
          : null,
      comentario:
          index < comments.length ? comments[index]?.toString() ?? '' : '',
      metodoPago: index < methods.length &&
              metodosPagoPermitidos.contains(methods[index]?.toString())
          ? methods[index].toString()
          : null,
      numeroCheque: _numeroChequeAt(
        checkNumbers,
        index,
        index < methods.length ? methods[index]?.toString() : null,
      ),
      bancoEmisorCheque: index < bankIds.length &&
              index < methods.length &&
              methods[index]?.toString() == 'cheque'
          ? bankIds[index]?.toString()
          : null,
      fechaCheque: index < checkDates.length && checkDates[index] != null
          ? DateTime.tryParse(checkDates[index].toString())
          : null,
    );
    if (index < dates.length && dates[index] != null) {
      payment.fecha = DateTime.tryParse(dates[index].toString());
    }
    return payment;
  });
  while (payments.length < 2) {
    payments.add(Abono());
  }
  return GlobalInvoiceRow(
    reportMonth: data['mes_reporte']?.toString() ?? '',
    paymentDate: DateTime.tryParse(data['fecha_programada']?.toString() ?? ''),
    row: FilaVenta(
      numero: (data['nro_fila'] as num?)?.toInt() ?? 0,
      referencia: data['ref_fact']?.toString() ?? '',
      cliente: data['cliente']?.toString() ?? '',
      nombreComercial: data['nombre_comercial']?.toString() ?? '',
      fecha: data['fecha']?.toString() ?? '',
      numeroFactura: data['nro_fact']?.toString() ?? '',
      vendedor: data['vendedor']?.toString() ?? '',
      esmalte: (data['esmaltes'] as num?)?.toInt() ?? 0,
      venta: (data['venta'] as num?)?.toDouble() ?? 0,
      paymentTermDays: (data['plazo_pago_dias'] as num?)?.toInt(),
      customerId: data['customer_id']?.toString(),
      scheduledDate:
          DateTime.tryParse(data['fecha_programada']?.toString() ?? ''),
      operationalStatus: data['operational_status']?.toString() ?? 'normal',
      abonos: payments,
    ),
  );
}

Map<String, dynamic> globalInvoiceRowToJson(GlobalInvoiceRow item) {
  final row = item.row;
  return {
    'mes_reporte': item.reportMonth,
    'nro_fila': row.numero,
    'ref_fact': row.referencia,
    'nro_fact': row.numeroFactura,
    'cliente': row.cliente,
    'nombre_comercial': row.nombreComercial,
    'fecha': row.fecha,
    'vendedor': row.vendedor,
    'esmaltes': row.esmalte,
    'venta': row.venta,
    'plazo_pago_dias': row.paymentTermDays,
    'customer_id': row.customerId,
    'fecha_programada': row.scheduledDate?.toIso8601String(),
    'operational_status': row.operationalStatus,
    'abonos': row.abonos.map((payment) => payment.valor).toList(),
    'numeros_recibo':
        row.abonos.map((payment) => payment.numeroRecibo).toList(),
    'comentarios_abonos':
        row.abonos.map((payment) => payment.comentario).toList(),
    'fechas_abonos':
        row.abonos.map((payment) => payment.fecha?.toIso8601String()).toList(),
    'metodos_pago_abonos':
        row.abonos.map((payment) => payment.metodoPago).toList(),
    'numeros_cheque_abonos':
        row.abonos.map((payment) => payment.numeroCheque).toList(),
    'bancos_emisores_abonos':
        row.abonos.map((payment) => payment.bancoEmisorCheque).toList(),
    'fechas_cheque_abonos': row.abonos
        .map((payment) => payment.fechaCheque?.toIso8601String())
        .toList(),
  };
}

class SupabaseReportesService {
  SupabaseReportesService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<InvoiceSequenceCheckResult> verificarSecuenciaFacturas() async {
    final response = await _client.rpc('verify_invoice_sequence');
    if (response is! Map) {
      throw const FormatException(
          'La verificación devolvió una respuesta inválida.');
    }
    return invoiceSequenceCheckFromJson(Map<String, dynamic>.from(response));
  }

  Future<InvoiceDetailSnapshot?> obtenerDetalleFactura(
      String canonicalReference) async {
    final reference = canonicalReference.trim();
    if (reference.isEmpty) return null;
    final response = await _client.rpc(
      'get_invoice_detail',
      params: {'p_ref_fact': reference},
    );
    if (response == null) return null;
    final snapshot = invoiceDetailSnapshotFromJson(
      Map<String, dynamic>.from(response as Map),
    );
    final term = await _client
        .from('invoice_payment_terms')
        .select('customer_id')
        .eq('factura_id', reference)
        .eq('active', true)
        .maybeSingle();
    snapshot.invoice.customerId = term?['customer_id']?.toString();
    return snapshot;
  }

  Future<List<GlobalInvoiceRow>> buscarFilasGlobales(
    String query, {
    required int offset,
    int limit = 50,
  }) =>
      _buscarFilas(
        'enterprise_search_invoice_rows',
        query,
        offset: offset,
        limit: limit,
      );

  Future<List<GlobalInvoiceRow>> buscarFilasCalendario(
    String query, {
    required int offset,
    int limit = 50,
  }) =>
      _buscarFilas(
        'enterprise_search_calendar_invoice_rows',
        query,
        offset: offset,
        limit: limit,
      );

  Future<List<GlobalInvoiceRow>> _buscarFilas(
    String rpc,
    String query, {
    required int offset,
    required int limit,
  }) async {
    try {
      return await _buscarFilasOnline(rpc, query, offset: offset, limit: limit);
    } catch (error, stackTrace) {
      final scope = await _offlineScope();
      final cached = scope == null
          ? const <Map<String, dynamic>>[]
          : await OfflineLocalDatabase.instance
              .readPrefix('confirmed:global_invoice_rows:${scope.fingerprint}')
              .then((records) => records
                  .expand((record) {
                    final items = record['items'];
                    return items is List
                        ? items.whereType<Map>()
                        : const <Map>[];
                  })
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList());
      final normalized = query.trim().toLowerCase();
      final filtered = cached
          .map(globalInvoiceRowFromJson)
          .where((item) => _globalSearchText(item).contains(normalized))
          .toList(growable: false);
      if (offset < filtered.length) {
        return filtered.skip(offset).take(limit).toList(growable: false);
      }
      if (cached.isNotEmpty) return const <GlobalInvoiceRow>[];
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<List<GlobalInvoiceRow>> _buscarFilasOnline(
    String rpc,
    String query, {
    required int offset,
    required int limit,
  }) async {
    final response = await _client.rpc(
      rpc,
      params: {
        'p_search': query.trim(),
        'p_offset': offset,
        'p_limit': limit,
      },
    );
    final result = List<Map<String, dynamic>>.from(response as List)
        .map(globalInvoiceRowFromJson)
        .toList();
    final references = result
        .map((item) => item.row.referencia.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (references.isNotEmpty) {
      final dateRows = List<Map<String, dynamic>>.from(await _client
          .from('reportes_ventas')
          .select(
              'mes_reporte,nro_fila,ref_fact,fechas_abonos,bancos_emisores_abonos')
          .inFilter('ref_fact', references));
      final datesByKey = <String, List?>{
        for (final row in dateRows)
          '${row['mes_reporte']}\u0000${row['nro_fila']}\u0000${row['ref_fact']}':
              row['fechas_abonos'] as List?,
      };
      for (final item in result) {
        final dates = datesByKey[
            '${item.reportMonth}\u0000${item.row.numero}\u0000${item.row.referencia}'];
        if (dates != null) {
          for (var index = 0;
              index < item.row.abonos.length && index < dates.length;
              index++) {
            item.row.abonos[index].fecha = dates[index] == null
                ? null
                : DateTime.tryParse(dates[index].toString());
          }
        }
        final bankIds = dateRows.firstWhere(
          (row) =>
              '${row['mes_reporte']}\u0000${row['nro_fila']}\u0000${row['ref_fact']}' ==
              '${item.reportMonth}\u0000${item.row.numero}\u0000${item.row.referencia}',
          orElse: () => const <String, dynamic>{},
        )['bancos_emisores_abonos'];
        if (bankIds is List) {
          for (var index = 0;
              index < item.row.abonos.length && index < bankIds.length;
              index++) {
            if (item.row.abonos[index].metodoPago == 'cheque') {
              item.row.abonos[index].bancoEmisorCheque =
                  bankIds[index]?.toString();
            }
          }
        }
      }
    }
    final missing = result
        .where((item) => item.row.customerId?.isNotEmpty != true)
        .map((item) => item.row.referencia.trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (missing.isNotEmpty) {
      final terms = List<Map<String, dynamic>>.from(await _client
          .from('invoice_payment_terms')
          .select('factura_id,customer_id')
          .inFilter('factura_id', missing)
          .eq('active', true));
      final ids = {
        for (final term in terms)
          term['factura_id'].toString(): term['customer_id'].toString(),
      };
      for (final item in result) {
        item.row.customerId ??= ids[item.row.referencia.trim()];
      }
    }
    final scope = await _offlineScope();
    if (scope != null && result.isNotEmpty) {
      final key = 'confirmed:global_invoice_rows:${scope.fingerprint}';
      final existing = await OfflineLocalDatabase.instance.read(key);
      final byId = <String, Map<String, dynamic>>{
        for (final raw in (existing?['items'] as List? ?? const []))
          if (raw is Map)
            '${raw['mes_reporte']}\u0000${raw['nro_fila']}\u0000${raw['ref_fact']}':
                Map<String, dynamic>.from(raw),
      };
      for (final item in result) {
        final raw = globalInvoiceRowToJson(item);
        byId['${raw['mes_reporte']}\u0000${raw['nro_fila']}\u0000${raw['ref_fact']}'] =
            raw;
      }
      await OfflineConfirmedCache.instance.replace(
        entity: 'global_invoice_rows',
        scope: scope,
        items: byId.values,
        complete: false,
      );
    }
    return result;
  }

  String _globalSearchText(GlobalInvoiceRow item) => [
        item.row.referencia,
        item.row.numeroFactura,
        item.row.cliente,
        item.row.nombreComercial,
        item.row.vendedor,
      ].join(' ').toLowerCase();

  Future<OfflineCacheScope?> _offlineScope() async {
    final user = _safeCurrentUser();
    if (user == null) return null;
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    var organizationId = metadata['organization_id']?.toString();
    if (organizationId == null || organizationId.isEmpty) {
      try {
        organizationId =
            (await _client.rpc('current_organization_id'))?.toString();
      } catch (_) {
        return null;
      }
    }
    final projectId = Uri.tryParse(_client.rest.url)?.host ?? '';
    final scope = OfflineCacheScope(
      projectId: projectId,
      userId: user.id,
      organizationId: organizationId ?? '',
    );
    return scope.isValid ? scope : null;
  }

  User? _safeCurrentUser() {
    try {
      return _client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> obtenerReportesMensuales() async {
    final respuesta = await _client
        .from('reportes_mensuales')
        .select('id, anio, mes')
        .order('anio', ascending: true)
        .order('mes', ascending: true);

    return List<Map<String, dynamic>>.from(respuesta);
  }

  Future<ReportAggregates> obtenerAgregadosReportes() async {
    final response = await _client.rpc('enterprise_report_aggregates');
    return ReportAggregates.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  Future<ReportesMensualesResumen> obtenerReportesMensualesResumen() async {
    final response = await _client.rpc('enterprise_monthly_report_aggregates');
    return ReportesMensualesResumen.fromJson(
      Map<String, dynamic>.from(response as Map),
    );
  }

  Future<List<Map<String, dynamic>>> obtenerFilasReporte(
    String mesReporte,
  ) async {
    final response = await _client
        .from('reportes_ventas')
        .select()
        .eq('mes_reporte', mesReporte)
        .order('nro_fila', ascending: true);
    return List<Map<String, dynamic>>.from(response);
  }

  /// Calcula el mismo saldo que [FilaVenta.saldo] para cada reporte existente.
  /// Supabase es la única fuente: no utiliza el estado ni el almacenamiento local.
  Future<List<CobroMensual>> obtenerCobrosMensuales() async {
    final resultados = await Future.wait([
      obtenerReportesMensuales(),
      _obtenerTodasLasFilas(),
      _obtenerTodasLasFacturas(),
    ]);
    return calcularCobrosMensuales(
      reportes: List<Map<String, dynamic>>.from(resultados[0] as List),
      filas: List<Map<String, dynamic>>.from(resultados[1] as List),
      facturas: List<Map<String, dynamic>>.from(resultados[2] as List),
    );
  }

  Future<List<Map<String, dynamic>>> _obtenerTodasLasFilas() =>
      _obtenerEnPaginas(
        (desde, hasta) => _client
            .from('reportes_ventas')
            .select('mes_reporte, ref_fact, vendedor, abonos')
            .range(desde, hasta),
      );

  Future<List<FilaVenta>> obtenerFilasConsolidadas() async {
    final resultados = await Future.wait([
      _obtenerEnPaginas(
        (desde, hasta) => _client
            .from('reportes_ventas')
            .select(
              'mes_reporte,nro_fila,ref_fact,vendedor,esmaltes,abonos,'
              'numeros_recibo,comentarios_abonos,fechas_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos',
            )
            .order('mes_reporte', ascending: false)
            .order('nro_fila', ascending: false)
            .range(desde, hasta),
      ),
      _obtenerEnPaginas(
        (desde, hasta) => _client
            .from('facturas_maestras')
            .select(
              'ref_fact,cliente,nombre_comercial,fecha,nro_fact,venta,'
              'operational_status,invoice_payment_terms(customer_id,billing_customers(payment_term_days))',
            )
            .range(desde, hasta),
      ),
    ]);
    return construirFilasConsolidadas(
      filas: resultados[0],
      facturas: resultados[1],
    );
  }

  /// Snapshot canónico para exportar: no depende de pestañas, widgets ni de la
  /// caché del reporte activo. Conserva el orden de fila de cada mes.
  Future<List<FilaVenta>> obtenerFilasParaReportes(
      Iterable<String> nombresReportes) async {
    final meses = nombresReportes.toSet().toList(growable: false);
    if (meses.isEmpty) return const [];
    final rows = List<Map<String, dynamic>>.from(await _client
        .from('reportes_ventas')
        .select('mes_reporte,nro_fila,ref_fact,vendedor,esmaltes,abonos,'
            'numeros_recibo,comentarios_abonos,fechas_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
        .inFilter('mes_reporte', meses)
        .order('mes_reporte')
        .order('nro_fila'));
    final refs = rows
        .map((row) => row['ref_fact']?.toString().trim() ?? '')
        .where((ref) => ref.isNotEmpty)
        .toSet()
        .toList();
    if (refs.isEmpty) return const [];
    final invoices = List<Map<String, dynamic>>.from(await _client
        .from('facturas_maestras')
        .select(
            'ref_fact,cliente,nombre_comercial,fecha,nro_fact,venta,operational_status,'
            'invoice_payment_terms(customer_id,billing_customers(payment_term_days))')
        .inFilter('ref_fact', refs));
    final result = construirFilasConsolidadas(filas: rows, facturas: invoices);
    result.sort((a, b) => a.numero.compareTo(b.numero));
    return result;
  }

  Future<List<Map<String, dynamic>>> _obtenerTodasLasFacturas() =>
      _obtenerEnPaginas(
        (desde, hasta) => _client
            .from('facturas_maestras')
            .select('ref_fact, venta, operational_status')
            .range(desde, hasta),
      );

  Future<List<Map<String, dynamic>>> _obtenerEnPaginas(
    Future<List<Map<String, dynamic>>> Function(int, int) consulta,
  ) =>
      obtenerTodasLasPaginas(consulta);

  static Future<List<Map<String, dynamic>>> obtenerTodasLasPaginas(
    Future<List<Map<String, dynamic>>> Function(int, int) consulta, {
    int tamano = 1000,
  }) async {
    final todos = <Map<String, dynamic>>[];
    while (true) {
      final pagina = await consulta(todos.length, todos.length + tamano - 1);
      todos.addAll(pagina);
      if (pagina.length < tamano) return todos;
    }
  }

  Future<void> guardarReporteMensual(int anio, int mes) async {
    await _client.rpc('enterprise_save_monthly_report', params: {
      'p_request_id': newRequestId(),
      'p_year': anio,
      'p_month': mes,
    });
  }

  Future<void> eliminarReporteMensual(int anio, int mes) async {
    await _client.rpc('enterprise_delete_monthly_report', params: {
      'p_request_id': newRequestId(),
      'p_year': anio,
      'p_month': mes,
    });
  }

  Future<void> eliminarFilasReporte(String mesReporte) async {
    await _client.rpc('enterprise_delete_report_rows', params: {
      'p_request_id': newRequestId(),
      'p_report_name': mesReporte,
    });
  }

  Future<Factura?> buscarFacturaPorRef(String referencia) async {
    final ref = referencia.trim();
    if (ref.isEmpty) return null;

    final respuesta = await _client
        .from('facturas_maestras')
        .select()
        .eq('ref_fact', ref)
        .maybeSingle();
    if (respuesta == null) return null;

    return Factura(
      cliente: respuesta['cliente']?.toString() ?? '',
      nombreComercial: respuesta['nombre_comercial']?.toString() ?? '',
      fecha: respuesta['fecha']?.toString() ?? '',
      secuencial: respuesta['nro_fact']?.toString() ?? ref,
      total: (respuesta['venta'] as num?)?.toDouble() ?? 0,
      identificacionComprador:
          respuesta['identificacion_comprador']?.toString() ?? '',
      tipoIdentificacionComprador:
          respuesta['tipo_identificacion_comprador']?.toString() ?? '',
      direccionComprador: respuesta['direccion_comprador']?.toString() ?? '',
      telefonoComprador: respuesta['telefono_comprador']?.toString() ?? '',
      correoComprador: respuesta['correo_comprador']?.toString() ?? '',
      operationalStatus:
          respuesta['operational_status']?.toString() ?? 'normal',
    );
  }

  Future<DateTime?> obtenerFechaCobro(String referencia) async {
    final ref = referencia.trim();
    if (ref.isEmpty) return null;
    final response = await _client
        .from('payment_reminders')
        .select('payment_date,active')
        .eq('factura_id', ref)
        .maybeSingle();
    if (response == null || response['active'] == false) return null;
    final master = await _client
        .from('facturas_maestras')
        .select('venta,operational_status')
        .eq('ref_fact', ref)
        .maybeSingle();
    if (master?['operational_status']?.toString() == 'cancelled') return null;
    final sale = (master?['venta'] as num?)?.toDouble();
    if (sale != null) {
      final rows = await _client
          .from('reportes_ventas')
          .select('abonos')
          .eq('ref_fact', ref);
      final paid = (rows as List).fold<double>(0, (sum, row) {
        final values = row['abonos'] as List? ?? const [];
        return sum +
            values.fold<double>(
                0,
                (subtotal, value) =>
                    subtotal + ((value as num?)?.toDouble() ?? 0));
      });
      if (paid + .005 >= sale) return null;
    }
    return DateTime.tryParse(response['payment_date']?.toString() ?? '');
  }

  Future<void> guardarFactura(Factura factura) => _guardarFacturaRpc(factura);

  Future<void> guardarFacturas(Iterable<Factura> facturas) async {
    for (final factura in facturas) {
      await _guardarFacturaRpc(factura);
    }
  }

  Future<int> importarFacturasMensuales(
      Iterable<Factura> facturas, int anio, int mes) async {
    final lote = facturas.toList(growable: false);
    if (lote.any((factura) => parseInvoiceDate(factura.fecha) == null)) {
      throw const FormatException('Fecha de factura inválida.');
    }
    final result = await _client.rpc('enterprise_import_monthly_invoices',
        params: construirParametrosImportarFacturas(
          facturas: lote,
          anio: anio,
          mes: mes,
          requestId: newRequestId(),
        ));
    return (result as num).toInt();
  }

  Future<Set<String>> referenciasExistentesDelReporte(
      Iterable<String> referencias, int anio, int mes) async {
    final values =
        referencias.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (values.isEmpty) return {};
    final rows = await _client
        .from('facturas_maestras')
        .select('ref_fact')
        .inFilter('ref_fact', values);
    return List<Map<String, dynamic>>.from(rows)
        .map((row) => row['ref_fact']?.toString().trim() ?? '')
        .toSet();
  }

  Future<List<CustomerImportResolution>> resolverClientesImportacion(
      Iterable<ReviewableInvoice> invoices) async {
    final payload = buildCustomerResolutionPayload(invoices);
    if (payload.isEmpty) return const [];
    final value = await _client.rpc('resolve_enterprise_import_customers',
        params: {'p_customers': payload});
    return List<Map<String, dynamic>>.from(value as List)
        .map(CustomerImportResolution.fromJson)
        .toList(growable: false);
  }

  Future<int> importarFacturasMensualesAsignadas(
      Iterable<FacturaAsignada> facturas, int anio, int mes) async {
    final lote = facturas.toList(growable: false);
    validarFacturasAsignadasParaImportacion(lote);
    final catalogRows = await _client.from('vendedores').select('codigo');
    validarVendedoresContraCatalogo(
      facturas: lote,
      codigosCatalogo: List<Map<String, dynamic>>.from(catalogRows)
          .map((row) => row['codigo']?.toString() ?? ''),
    );
    final result = await _client.rpc('enterprise_import_monthly_invoices',
        params: construirParametrosImportarFacturas(
            facturasAsignadas: lote,
            anio: anio,
            mes: mes,
            requestId: newRequestId()));
    final reportName =
        CobroMensual(anio: anio, mes: mes, valorPorCobrar: 0).nombre;
    final references =
        lote.map((item) => item.factura.secuencial.trim()).toList();
    final persisted = await _client
        .from('reportes_ventas')
        .select('ref_fact,vendedor,nro_fila,abonos,numeros_recibo,'
            'comentarios_abonos,fechas_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
        .eq('mes_reporte', reportName)
        .inFilter('ref_fact', references)
        .order('nro_fila', ascending: true);
    verificarVendedoresPersistidos(
        esperadas: lote,
        persistidas: List<Map<String, dynamic>>.from(persisted));
    return (result as num).toInt();
  }

  Future<void> guardarFechasAbonos({
    required String mesReporte,
    required int numeroFila,
    required List<DateTime?> fechas,
  }) async {
    await _client.rpc('enterprise_set_report_payment_dates', params: {
      'p_request_id': newRequestId(),
      'p_report_name': mesReporte,
      'p_row_number': numeroFila,
      'p_payment_dates': fechas
          .map((date) => date?.toIso8601String().substring(0, 10))
          .toList(growable: false),
    });
  }

  Future<FilaVenta> guardarAbono({
    required FilaVenta fila,
    required String mesReporte,
    required int indice,
    required Abono nuevo,
    required bool esNuevo,
    String? requestIdOverride,
  }) async {
    final canonicos =
        fila.abonos.where(_esAbonoCanonico).toList(growable: false);
    final indiceCanonico = esNuevo
        ? canonicos.length
        : fila.abonos.take(indice).where(_esAbonoCanonico).length;
    final anterior = esNuevo ? Abono() : fila.abonos[indice];
    final requestId = requestIdOverride ?? newRequestId();
    final paymentIndex = indiceCanonico;
    final expectedCanonical = nuevo;
    try {
      await _client.rpc('enterprise_record_report_payment',
          params: construirParametrosGuardarAbono(
            fila: fila,
            mesReporte: mesReporte,
            indice: indiceCanonico,
            anterior: anterior,
            nuevo: nuevo,
            esNuevo: esNuevo,
            requestId: requestId,
          )..['p_check_date'] = nuevo.metodoPago == 'cheque'
              ? nuevo.fechaCheque?.toIso8601String().substring(0, 10)
              : null);
    } catch (error, stackTrace) {
      // The function returns void. A transport/protocol failure can therefore
      // arrive after PostgreSQL committed the mutation. Always read the
      // canonical row before classifying the operation as failed.
      final snapshot = await _leerFilaConPagos(fila, mesReporte);
      if (snapshot != null &&
          _paymentMatchesAt(snapshot, paymentIndex, expectedCanonical)) {
        return snapshot;
      }
      if (error is PostgrestException && _esConflictoAbono(error)) {
        throw ReportPaymentConflictException(
          snapshot: snapshot ?? fila,
          cause: error,
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    final snapshot = await _leerFilaConPagos(fila, mesReporte);
    if (snapshot != null &&
        _paymentMatchesAt(snapshot, paymentIndex, expectedCanonical)) {
      return snapshot;
    }
    throw ReportPaymentConflictException(snapshot: snapshot ?? fila);
  }

  bool _paymentMatchesAt(FilaVenta row, int index, Abono expected) {
    final payments = row.abonos.where(_esAbonoCanonico).toList(growable: false);
    return index >= 0 &&
        index < payments.length &&
        abonoCoincideCanonico(payments[index], expected);
  }

  bool _esConflictoAbono(PostgrestException error) {
    final text = '${error.code} ${error.message} ${error.details} ${error.hint}'
        .toLowerCase();
    return text.contains('payment_conflict') ||
        text.contains('reload_and_confirm');
  }

  Future<FilaVenta?> obtenerFilaCanonica(FilaVenta fila, String mesReporte) =>
      _leerFilaConPagos(fila, mesReporte);

  Future<FilaVenta?> _leerFilaConPagos(
      FilaVenta fila, String mesReporte) async {
    final persisted = await _client
        .from('reportes_ventas')
        .select(
            'ref_fact,nro_fila,abonos,numeros_recibo,comentarios_abonos,fechas_abonos,fechas_cheque_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
        .eq('ref_fact', fila.referencia.trim())
        .eq('mes_reporte', mesReporte)
        .maybeSingle();
    if (persisted == null) return null;
    final invoice = await _client
        .from('facturas_maestras')
        .select('venta,operational_status')
        .eq('ref_fact', persisted['ref_fact']?.toString() ?? fila.referencia)
        .maybeSingle();
    final abonos = persisted['abonos'] as List? ?? const [];
    final recibos = persisted['numeros_recibo'] as List? ?? const [];
    final comentarios = persisted['comentarios_abonos'] as List? ?? const [];
    final fechas = persisted['fechas_abonos'] as List? ?? const [];
    final metodos = persisted['metodos_pago_abonos'] as List? ?? const [];
    final numerosCheque =
        persisted['numeros_cheque_abonos'] as List? ?? const [];
    final bancos = persisted['bancos_emisores_abonos'] as List? ?? const [];
    final fechasCheque = persisted['fechas_cheque_abonos'] as List? ?? const [];
    final confirmada = FilaVenta.fromJson(fila.toJson());
    confirmada
      ..referencia = persisted['ref_fact']?.toString() ?? fila.referencia
      ..venta = (invoice?['venta'] as num?)?.toDouble() ?? fila.venta
      ..operationalStatus =
          invoice?['operational_status']?.toString() ?? fila.operationalStatus;
    confirmada.abonos
      ..clear()
      ..addAll(List<Abono>.generate(abonos.length, (index) {
        final payment = Abono(
          valor: (abonos[index] as num).toDouble(),
          numeroRecibo: index < recibos.length && recibos[index] != null
              ? int.tryParse(recibos[index].toString())
              : null,
          comentario: index < comentarios.length
              ? comentarios[index]?.toString() ?? ''
              : '',
          fecha: index < fechas.length && fechas[index] != null
              ? DateTime.tryParse(fechas[index].toString())
              : null,
          fechaCheque:
              index < fechasCheque.length && fechasCheque[index] != null
                  ? DateTime.tryParse(fechasCheque[index].toString())
                  : null,
          metodoPago: index < metodos.length &&
                  metodosPagoPermitidos.contains(metodos[index]?.toString())
              ? metodos[index].toString()
              : null,
          numeroCheque: _numeroChequeAt(
            numerosCheque,
            index,
            index < metodos.length ? metodos[index]?.toString() : null,
          ),
          bancoEmisorCheque: index < bancos.length &&
                  index < metodos.length &&
                  metodos[index]?.toString() == 'cheque'
              ? bancos[index]?.toString()
              : null,
        );
        return payment;
      }));
    while (confirmada.abonos.length < 2) {
      confirmada.abonos.add(Abono());
    }
    return confirmada;
  }

  Future<FilaVenta> guardarFila(FilaVenta fila, String mesReporte) async {
    final referencia = fila.referencia.trim();

    final date = parseInvoiceDate(fila.fecha);
    if (referencia.isNotEmpty && date == null) {
      throw const FormatException('Fecha de factura inválida.');
    }
    final anterior = referencia.isNotEmpty
        ? await _client
            .from('reportes_ventas')
            .select('fechas_abonos')
            .eq('ref_fact', referencia)
            .eq('mes_reporte', mesReporte)
            .maybeSingle()
        : await _client
            .from('reportes_ventas')
            .select('fechas_abonos')
            .eq('nro_fila', fila.numero)
            .eq('mes_reporte', mesReporte)
            .maybeSingle();
    final fechasAnteriores = anterior?['fechas_abonos'] as List? ?? const [];
    await _client.rpc(
      'enterprise_save_report_row',
      params: construirParametrosGuardarFila(
        fila: fila,
        mesReporte: mesReporte,
        requestId: newRequestId(),
        invoiceDate: date,
      ),
    );
    var persistida = referencia.isNotEmpty
        ? await _client
            .from('reportes_ventas')
            .select(
                'abonos,numeros_recibo,comentarios_abonos,fechas_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
            .eq('ref_fact', referencia)
            .eq('mes_reporte', mesReporte)
            .single()
        : await _client
            .from('reportes_ventas')
            .select(
                'abonos,numeros_recibo,comentarios_abonos,fechas_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
            .eq('nro_fila', fila.numero)
            .eq('mes_reporte', mesReporte)
            .single();
    final abonos = persistida['abonos'] as List? ?? const [];
    final proposedPayments =
        fila.abonos.where(_esAbonoCanonico).toList(growable: false);
    final fechasDeseadas = List<DateTime?>.generate(abonos.length, (index) {
      if (index < proposedPayments.length &&
          proposedPayments[index].fecha != null) {
        return proposedPayments[index].fecha;
      }
      if (index < fechasAnteriores.length && fechasAnteriores[index] != null) {
        return DateTime.tryParse(fechasAnteriores[index].toString());
      }
      return null;
    });
    await guardarFechasAbonos(
      mesReporte: mesReporte,
      numeroFila: fila.numero,
      fechas: fechasDeseadas,
    );
    persistida = referencia.isNotEmpty
        ? await _client
            .from('reportes_ventas')
            .select(
                'abonos,numeros_recibo,comentarios_abonos,fechas_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
            .eq('ref_fact', referencia)
            .eq('mes_reporte', mesReporte)
            .single()
        : await _client
            .from('reportes_ventas')
            .select(
                'abonos,numeros_recibo,comentarios_abonos,fechas_abonos,metodos_pago_abonos,numeros_cheque_abonos,bancos_emisores_abonos')
            .eq('nro_fila', fila.numero)
            .eq('mes_reporte', mesReporte)
            .single();
    final persistedAmounts = persistida['abonos'] as List? ?? const [];
    final recibos = persistida['numeros_recibo'] as List? ?? const [];
    final comentarios = persistida['comentarios_abonos'] as List? ?? const [];
    final fechas = persistida['fechas_abonos'] as List? ?? const [];
    final metodos = persistida['metodos_pago_abonos'] as List? ?? const [];
    final numerosCheque =
        persistida['numeros_cheque_abonos'] as List? ?? const [];
    final confirmada = FilaVenta.fromJson(fila.toJson());
    confirmada.abonos
      ..clear()
      ..addAll(List<Abono>.generate(persistedAmounts.length, (indice) {
        final pago = Abono(
          valor: (persistedAmounts[indice] as num).toDouble(),
          numeroRecibo: indice < recibos.length && recibos[indice] != null
              ? int.parse(recibos[indice].toString())
              : null,
          comentario: indice < comentarios.length
              ? comentarios[indice]?.toString() ?? ''
              : '',
          metodoPago: indice < metodos.length &&
                  metodosPagoPermitidos.contains(metodos[indice]?.toString())
              ? metodos[indice].toString()
              : null,
          numeroCheque: _numeroChequeAt(
            numerosCheque,
            indice,
            indice < metodos.length ? metodos[indice]?.toString() : null,
          ),
        );
        if (indice < fechas.length && fechas[indice] != null) {
          pago.fecha = DateTime.tryParse(fechas[indice].toString());
        }
        return pago;
      }));
    while (confirmada.abonos.length < 2) {
      confirmada.abonos.add(Abono());
    }
    return confirmada;
  }

  Future<void> reactivarFactura({
    required String referencia,
    required String codigoVendedor,
    required String mesReporte,
    required int numeroFila,
  }) async {
    await _client.rpc('enterprise_reactivate_invoice', params: {
      'p_request_id': newRequestId(),
      'p_ref_fact': referencia.trim(),
      'p_seller_code': codigoVendedor.trim().toUpperCase(),
      'p_report_name': mesReporte,
      'p_row_number': numeroFila,
    });
  }

  Future<void> anularFactura({
    required String referencia,
    required InvoiceCancellation cancellation,
    required String mesReporte,
    required int numeroFila,
  }) async {
    if (cancellation.status != InvoiceOperationalStatus.cancelled ||
        cancellation.method == null ||
        cancellation.confirmedAt == null) {
      throw const FormatException('Datos de anulación incompletos.');
    }
    await _client.rpc('enterprise_cancel_invoice', params: {
      'p_request_id': newRequestId(),
      'p_ref_fact': referencia.trim(),
      'p_report_name': mesReporte,
      'p_row_number': numeroFila,
      'p_cancellation_method':
          cancellation.method == InvoiceCancellationMethod.sri
              ? 'sri'
              : 'credit_note',
      'p_cancellation_confirmed_at':
          cancellation.confirmedAt!.toIso8601String().substring(0, 10),
      'p_credit_note_number': cancellation.creditNoteNumber?.trim(),
      'p_reason': cancellation.comment?.trim(),
    });
  }

  Future<FilaVenta> eliminarAbono(
      FilaVenta fila, String mesReporte, int indice, Abono esperado,
      {String? requestId}) async {
    if (fila.anulada) {
      throw StateError('Factura anulada: las acciones están bloqueadas');
    }
    final canonicos =
        fila.abonos.where(_esAbonoCanonico).toList(growable: false);
    final indiceCanonico =
        fila.abonos.take(indice).where(_esAbonoCanonico).length;
    if (indiceCanonico >= canonicos.length ||
        !_abonosIguales(canonicos[indiceCanonico], esperado)) {
      throw ReportPaymentConflictException(
        snapshot: await _leerFilaConPagos(fila, mesReporte) ?? fila,
      );
    }

    Object? rpcError;
    StackTrace? rpcStackTrace;
    try {
      await _client.rpc('enterprise_delete_report_payment',
          params: construirParametrosEliminarAbono(
            fila: fila,
            mesReporte: mesReporte,
            indice: indiceCanonico,
            esperado: esperado,
            requestId: requestId ?? newRequestId(),
          ));
    } catch (error, stackTrace) {
      rpcError = error;
      rpcStackTrace = stackTrace;
    }

    // The RPC returns void. PostgREST can still surface a transport/protocol
    // error after PostgreSQL has committed the delete, so this read is
    // mandatory on both the success and exception paths.
    final confirmada = await _leerFilaConPagos(fila, mesReporte) ?? fila;

    final despuesCanonicos = confirmada.abonos.where(_esAbonoCanonico).toList();
    if (abonoEliminadoEnSnapshotCanonico(
      antes: canonicos,
      despues: despuesCanonicos,
      indice: indiceCanonico,
    )) {
      return confirmada;
    }

    if (rpcError != null) {
      if (rpcError is PostgrestException && _esConflictoAbono(rpcError)) {
        throw ReportPaymentConflictException(
          snapshot: confirmada,
          cause: rpcError,
        );
      }
      Error.throwWithStackTrace(rpcError, rpcStackTrace!);
    }
    throw ReportPaymentConflictException(snapshot: confirmada);
  }

  Future<void> eliminarFila(int numeroFila, String mesReporte) =>
      _client.rpc('enterprise_delete_report_row', params: {
        'p_request_id': newRequestId(),
        'p_row_number': numeroFila,
        'p_report_name': mesReporte,
      });

  Future<void> eliminarFacturaMaestra(String referencia) async {
    final ref = referencia.trim();
    if (ref.isEmpty) {
      throw Exception('La referencia de la factura está vacía.');
    }

    await _client.rpc('enterprise_delete_invoice', params: {
      'p_request_id': newRequestId(),
      'p_factura_id': ref,
    });
  }

  Future<void> _guardarFacturaRpc(Factura factura) async {
    final date = parseInvoiceDate(factura.fecha);
    if (date == null) throw const FormatException('Fecha de factura inválida.');
    await _client.rpc('enterprise_upsert_invoice', params: {
      'p_request_id': newRequestId(),
      'p_ref_fact': factura.secuencial,
      'p_cliente': factura.cliente,
      'p_nombre_comercial': factura.nombreComercial,
      'p_fecha': date.toIso8601String().substring(0, 10),
      'p_nro_fact': factura.secuencial,
      'p_venta': factura.total,
      'p_identificacion_comprador': factura.identificacionComprador.trim(),
      'p_tipo_identificacion_comprador':
          factura.tipoIdentificacionComprador.trim(),
      'p_direccion_comprador': factura.direccionComprador.trim(),
      'p_telefono_comprador': factura.telefonoComprador.trim(),
      'p_correo_comprador': factura.correoComprador.trim(),
    });
  }

  Stream<List<Map<String, dynamic>>> observarFilas(String mesReporte) => _client
      .from('reportes_ventas')
      .stream(primaryKey: ['id'])
      .eq('mes_reporte', mesReporte)
      .order('nro_fila', ascending: true);
}
