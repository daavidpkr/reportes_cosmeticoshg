import 'fila_venta.dart';

enum InvoiceOperationalStatus { normal, pendingVerification, cancelled }

enum InvoiceCancellationMethod { sri, creditNote }

class InvoiceCancellation {
  const InvoiceCancellation({
    required this.status,
    this.method,
    this.confirmedAt,
    this.creditNoteNumber,
    this.comment,
  });
  final InvoiceOperationalStatus status;
  final InvoiceCancellationMethod? method;
  final DateTime? confirmedAt;
  final String? creditNoteNumber;
  final String? comment;
}

class Factura {
  const Factura({
    required this.cliente,
    required this.nombreComercial,
    required this.fecha,
    required this.secuencial,
    required this.total,
    this.identificacionComprador = '',
    this.tipoIdentificacionComprador = '',
    this.direccionComprador = '',
    this.telefonoComprador = '',
    this.correoComprador = '',
    this.operationalStatus = 'normal',
  });

  final String cliente;
  final String nombreComercial;
  final String fecha;
  final String secuencial;
  final double total;

  /// Internal customer identity. It is deliberately never rendered in UI/PDF.
  final String identificacionComprador;
  final String tipoIdentificacionComprador;
  final String direccionComprador;
  final String telefonoComprador;
  final String correoComprador;
  final String operationalStatus;

  Map<String, dynamic> toJson() => {
        'cliente': cliente,
        'nombreComercial': nombreComercial,
        'fecha': fecha,
        'secuencial': secuencial,
        'total': total,
        'identificacionComprador': identificacionComprador,
        'tipoIdentificacionComprador': tipoIdentificacionComprador,
        'direccionComprador': direccionComprador,
        'telefonoComprador': telefonoComprador,
        'correoComprador': correoComprador,
      };

  factory Factura.fromJson(Map<String, dynamic> json) => Factura(
        cliente: json['cliente'] as String? ?? '',
        nombreComercial: json['nombreComercial'] as String? ?? '',
        fecha: json['fecha'] as String? ?? '',
        secuencial: json['secuencial'] as String? ?? '',
        total: (json['total'] as num?)?.toDouble() ?? 0,
        identificacionComprador:
            json['identificacionComprador'] as String? ?? '',
        tipoIdentificacionComprador:
            json['tipoIdentificacionComprador'] as String? ?? '',
        direccionComprador: json['direccionComprador'] as String? ?? '',
        telefonoComprador: json['telefonoComprador'] as String? ?? '',
        correoComprador: json['correoComprador'] as String? ?? '',
        operationalStatus: json['operationalStatus']?.toString() ?? 'normal',
      );
}

class FacturaAsignada {
  const FacturaAsignada({
    required this.factura,
    required this.vendedor,
    this.paymentTermDays,
    this.esmaltes = 0,
    this.pago,
    this.cancellation,
  });

  final Factura factura;
  final String vendedor;

  /// Only supplied for a customer whose canonical term is missing.
  final int? paymentTermDays;
  final int esmaltes;

  /// Canonical full payment registered together with the initial import.
  final Abono? pago;
  final InvoiceCancellation? cancellation;
}
