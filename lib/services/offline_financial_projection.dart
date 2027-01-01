import '../models/fila_venta.dart';
import 'payment_completion.dart';
import 'offline_store.dart';

/// Separates the confirmed invoice snapshot from local mutations. A pending
/// payment is never returned as confirmed; it only contributes to the
/// estimated balance shown by an offline-capable consumer.
class OfflineFinancialProjection {
  const OfflineFinancialProjection({
    required this.confirmedPaidCents,
    required this.pendingDeltaCents,
    required this.invoiceTotalCents,
  });

  final int confirmedPaidCents;
  final int pendingDeltaCents;
  final int invoiceTotalCents;

  int get confirmedBalanceCents =>
      (invoiceTotalCents - confirmedPaidCents).clamp(0, invoiceTotalCents);
  int get estimatedPaidCents =>
      (confirmedPaidCents + pendingDeltaCents).clamp(0, invoiceTotalCents);
  int get estimatedBalanceCents =>
      (invoiceTotalCents - estimatedPaidCents).clamp(0, invoiceTotalCents);
  bool get hasPending => pendingDeltaCents != 0;

  double get confirmedBalance => confirmedBalanceCents / 100;
  double get estimatedBalance => estimatedBalanceCents / 100;
}

Future<OfflineFinancialProjection> projectInvoiceFinancials({
  required FilaVenta confirmed,
  required Iterable<OfflineOperation> operations,
}) async {
  var delta = 0;
  for (final operation in operations) {
    if (operation.entity == 'report_payment') {
      final payload = operation.payload;
      final payment = payload['payment'];
      if (payment is Map) {
        final proposed =
            moneyCents((payment['valor'] as num?)?.toDouble() ?? 0);
        final index = (payload['index'] as num?)?.toInt() ?? -1;
        final isNew = payload['is_new'] == true;
        final previous = !isNew && index >= 0 && index < confirmed.abonos.length
            ? moneyCents(confirmed.abonos[index].valor)
            : 0;
        delta += proposed - previous;
      }
    } else if (operation.entity == 'report_payment_delete') {
      final payload = operation.payload;
      final expected = payload['expected'];
      if (expected is Map) {
        delta -= moneyCents((expected['valor'] as num?)?.toDouble() ?? 0);
      }
    }
  }
  return OfflineFinancialProjection(
    confirmedPaidCents: confirmed.abonos.fold<int>(
      0,
      (sum, payment) => sum + moneyCents(payment.valor),
    ),
    pendingDeltaCents: delta,
    invoiceTotalCents: moneyCents(confirmed.venta),
  );
}
