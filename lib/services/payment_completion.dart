import '../models/fila_venta.dart';

/// Converts monetary values to integer cents without comparing binary doubles.
/// Values arrive from JSON as numbers, but their textual representation is the
/// decimal value that was persisted by the API.
int moneyCents(num value) {
  final text = value.toString().trim();
  final match = RegExp(r'^([+-]?)(\d+)(?:\.(\d+))?$').firstMatch(text);
  if (match == null) {
    throw FormatException('Invalid monetary value: $value');
  }
  final whole = int.parse(match.group(2)!);
  final fraction = match.group(3) ?? '';
  final firstTwo = fraction.padRight(2, '0').substring(0, 2);
  var cents = whole * 100 + int.parse(firstTwo);
  if (fraction.length > 2 && int.parse(fraction[2]) >= 5) cents++;
  return match.group(1) == '-' ? -cents : cents;
}

int invoiceBalanceCents(FilaVenta invoice) {
  final paid = invoice.abonos.fold<int>(
    0,
    (sum, payment) => sum + moneyCents(payment.valor),
  );
  return moneyCents(invoice.venta) - paid;
}

bool isFullPaymentTransition(FilaVenta before, FilaVenta after) {
  if (before.anulada || after.anulada || after.pendienteVerificacion) {
    return false;
  }
  return invoiceBalanceCents(before) > 0 && invoiceBalanceCents(after) == 0;
}

String paymentOperationKey(FilaVenta invoice) {
  final payments = invoice.abonos
      .map((payment) =>
          '${moneyCents(payment.valor)}:${payment.numeroRecibo ?? ''}:${payment.fecha?.toIso8601String() ?? ''}:${payment.metodoPago ?? ''}:${payment.numeroCheque ?? ''}:${payment.comentario}')
      .join('|');
  return '${invoice.referencia.trim()}|${moneyCents(invoice.venta)}|$payments';
}
