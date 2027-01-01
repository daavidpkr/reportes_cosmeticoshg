// Supabase serializa este valor como JSON. Este límite es positivo, cabe en
// PostgreSQL bigint y no pierde precisión cuando Flutter se ejecuta en web.
const int maxNumeroReciboSeguro = 9007199254740991;

bool esVendedorAnulado(String vendedor) {
  final normalizado = vendedor.trim().toUpperCase();
  return normalizado == 'ANUL' || normalizado == 'ANULADA';
}

/// The structured operational status is the only cancellation source.
bool esAnulada({String? operationalStatus, String? vendedor}) {
  final status = operationalStatus?.trim().toLowerCase();
  return status == 'cancelled';
}

/// Converts the visual cancellation option into the only seller value that
/// may be persisted. Cancellation itself belongs to operationalStatus.
String vendedorPersistible(String value) {
  final limpio = value.trim();
  return esVendedorAnulado(limpio) ? '' : limpio;
}

String? validarNumeroRecibo(String valor) {
  final limpio = valor.trim();
  if (limpio.isEmpty) return null;
  if (!RegExp(r'^\d+$').hasMatch(limpio)) {
    return 'El número de recibo debe ser un entero mayor que cero.';
  }
  final numero = int.tryParse(limpio);
  if (numero == null || numero > maxNumeroReciboSeguro) {
    return 'El número de recibo debe ser un entero mayor que cero.';
  }
  if (numero == 0) {
    return 'El número de recibo debe ser un entero mayor que cero.';
  }
  return null;
}

String? validarValorAbono(String valor) {
  final numero = double.tryParse(valor.trim().replaceAll(',', '.'));
  if (numero == null || !numero.isFinite || numero <= 0) {
    return 'Ingresa un valor de abono válido mayor que cero';
  }
  return null;
}

const metodosPagoPermitidos = <String>{
  'transferencia',
  'efectivo',
  'cheque',
};

class BancoEmisorCheque {
  const BancoEmisorCheque(
      {required this.id, required this.nombre, required this.asset});

  final String id;
  final String nombre;
  final String asset;

  String get nombreCompleto => switch (id) {
        'internacional' => 'Banco Internacional',
        'austro' => 'Banco del Austro',
        'pichincha' => 'Banco Pichincha',
        'pacifico' => 'Banco del Pacífico',
        'produbanco' => 'Produbanco (Banco de la Producción)',
        _ => nombre,
      };
}

const bancosEmisoresCheque = <BancoEmisorCheque>[
  BancoEmisorCheque(
      id: 'internacional',
      nombre: 'Banco Internacional',
      asset: 'assets/images/banks/internacional.webp'),
  BancoEmisorCheque(
      id: 'austro',
      nombre: 'Banco del Austro',
      asset: 'assets/images/banks/austro.webp'),
  BancoEmisorCheque(
      id: 'pichincha',
      nombre: 'Banco Pichincha',
      asset: 'assets/images/banks/pichincha.webp'),
  BancoEmisorCheque(
      id: 'pacifico',
      nombre: 'Bnc. Pacífico',
      asset: 'assets/images/banks/pacifico.webp'),
  BancoEmisorCheque(
      id: 'produbanco',
      nombre: 'Produbanco (Banco de la Producción)',
      asset: 'assets/images/banks/produbanco.webp'),
];

BancoEmisorCheque? bancoEmisorChequePorId(String? id) {
  for (final bank in bancosEmisoresCheque) {
    if (bank.id == id) return bank;
  }
  return null;
}

String etiquetaMetodoPago(String? metodo) {
  switch (metodo) {
    case 'transferencia':
      return 'Transferencia';
    case 'efectivo':
      return 'Efectivo';
    case 'cheque':
      return 'Cheque';
    default:
      return 'Sin registrar';
  }
}

/// Returns the calendar date at the instant in Ecuador (UTC-05:00).
/// Payment dates deliberately ignore the device time zone and invoice date.
DateTime fechaEcuadorDesdeUtc(DateTime instant) {
  final ecuador = instant.toUtc().subtract(const Duration(hours: 5));
  return DateTime(ecuador.year, ecuador.month, ecuador.day);
}

DateTime fechaActualEcuador() => fechaEcuadorDesdeUtc(DateTime.now().toUtc());

class Abono {
  Abono({
    this.valor = 0,
    this.numeroRecibo,
    this.comentario = '',
    this.fecha,
    this.metodoPago,
    this.numeroCheque,
    this.bancoEmisorCheque,
    this.fechaCheque,
  });

  double valor;
  int? numeroRecibo;
  String comentario;
  DateTime? fecha;
  String? metodoPago;
  String? numeroCheque;
  String? bancoEmisorCheque;
  DateTime? fechaCheque;

  Map<String, dynamic> toJson() => {
        'valor': valor,
        'numeroRecibo': numeroRecibo,
        'comentario': comentario,
        'fecha': fecha?.toIso8601String(),
        'metodoPago': metodoPago,
        'numeroCheque': numeroCheque,
        'bancoEmisorCheque': bancoEmisorCheque,
        'fechaCheque': fechaCheque?.toIso8601String(),
      };
  factory Abono.fromJson(Map<String, dynamic> json) => Abono(
        valor: (json['valor'] as num?)?.toDouble() ?? 0,
        numeroRecibo: (json['numeroRecibo'] as num?)?.toInt(),
        comentario: json['comentario'] as String? ?? '',
        fecha: DateTime.tryParse(json['fecha']?.toString() ?? ''),
        metodoPago: metodosPagoPermitidos.contains(json['metodoPago'])
            ? json['metodoPago'] as String
            : null,
        numeroCheque: json['numeroCheque']?.toString().trim().isEmpty ?? true
            ? null
            : json['numeroCheque'].toString().trim(),
        bancoEmisorCheque: bancosEmisoresCheque
                .any((bank) => bank.id == json['bancoEmisorCheque']?.toString())
            ? json['bancoEmisorCheque'].toString()
            : null,
        fechaCheque: DateTime.tryParse(json['fechaCheque']?.toString() ?? ''),
      );
}

/// Empty payment controls are UI placeholders, not historical payments.
bool esAbonoCanonico(Abono payment) =>
    payment.valor != 0 ||
    payment.numeroRecibo != null ||
    payment.comentario.trim().isNotEmpty ||
    payment.metodoPago != null ||
    payment.numeroCheque != null ||
    payment.bancoEmisorCheque != null ||
    payment.fechaCheque != null;

class FilaVenta {
  FilaVenta({
    required this.numero,
    this.referencia = '',
    this.cliente = '',
    this.nombreComercial = '',
    this.fecha = '',
    this.numeroFactura = '',
    this.vendedor = '',
    this.esmalte = 0,
    this.venta = 0,
    this.paymentTermDays,
    this.customerId,
    this.scheduledDate,
    this.operationalStatus = 'normal',
    List<Abono>? abonos,
  }) : abonos = abonos ?? [Abono(), Abono()];

  int numero;
  String referencia;
  String cliente;
  String nombreComercial;
  String fecha;
  String numeroFactura;
  String vendedor;
  int esmalte;
  double venta;

  /// Plazo vigente del cliente: null = sin establecer; 0 es válido.
  int? paymentTermDays;
  String? customerId;
  DateTime? scheduledDate;
  String operationalStatus;
  final List<Abono> abonos;

  double get totalAbonos => abonos.fold(0, (suma, abono) => suma + abono.valor);

  /// Historical mathematical balance, retained for audit and detail views.
  double get saldoMatematicoHistorico => venta - totalAbonos;

  /// Balance that may still be collected. A cancelled invoice is never
  /// receivable, even when it has an unpaid historical mathematical balance.
  double get saldoExigible => anulada ? 0 : saldoMatematicoHistorico;

  /// Canonical receivable balance used by operational consumers.
  double get saldo => saldoExigible;
  bool get anulada => esAnulada(
        operationalStatus: operationalStatus,
        vendedor: vendedor,
      );
  bool get pendienteVerificacion =>
      !anulada && operationalStatus == 'pending_verification';
  String get vendedorVisible {
    if (!anulada) return vendedor;
    final value = vendedor.trim();
    return value.isEmpty || esVendedorAnulado(value) ? 'No aplica' : value;
  }

  String get esmalteVisible => anulada ? '—' : '$esmalte';
  bool get pagada => !anulada && venta > 0 && saldoExigible <= 0.005;
  bool get abonoParcial => !anulada && totalAbonos > 0 && saldoExigible > 0;
  bool get tieneDatos =>
      referencia.trim().isNotEmpty ||
      cliente.trim().isNotEmpty ||
      nombreComercial.trim().isNotEmpty ||
      fecha.trim().isNotEmpty ||
      numeroFactura.trim().isNotEmpty ||
      vendedor.trim().isNotEmpty ||
      esmalte != 0 ||
      venta != 0 ||
      abonos.any(
        (abono) =>
            abono.valor != 0 ||
            abono.numeroRecibo != null ||
            abono.comentario.trim().isNotEmpty,
      );

  Map<String, dynamic> toJson() => {
        'numero': numero,
        'referencia': referencia,
        'cliente': cliente,
        'nombreComercial': nombreComercial,
        'fecha': fecha,
        'numeroFactura': numeroFactura,
        'vendedor': vendedor,
        'esmalte': esmalte,
        'venta': venta,
        'paymentTermDays': paymentTermDays,
        'customerId': customerId,
        'scheduledDate': scheduledDate?.toIso8601String(),
        'operationalStatus': operationalStatus,
        'abonos': abonos.map((item) => item.toJson()).toList(),
      };

  factory FilaVenta.fromJson(Map<String, dynamic> json) => FilaVenta(
        numero: json['numero'] as int? ?? 1,
        referencia: json['referencia'] as String? ?? '',
        cliente: json['cliente'] as String? ?? '',
        nombreComercial: json['nombreComercial'] as String? ?? '',
        fecha: json['fecha'] as String? ?? '',
        numeroFactura: json['numeroFactura'] as String? ?? '',
        vendedor: json['vendedor'] as String? ?? '',
        esmalte: json['esmalte'] as int? ?? 0,
        venta: (json['venta'] as num?)?.toDouble() ?? 0,
        paymentTermDays: (json['paymentTermDays'] as num?)?.toInt(),
        customerId: json['customerId']?.toString(),
        scheduledDate:
            DateTime.tryParse(json['scheduledDate']?.toString() ?? ''),
        operationalStatus: json['operationalStatus']?.toString() ?? '',
        abonos: (json['abonos'] as List<dynamic>? ?? const [])
            .map((item) => Abono.fromJson(item as Map<String, dynamic>))
            .toList(),
      );
}
