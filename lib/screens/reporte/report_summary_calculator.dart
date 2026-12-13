import '../../models/fila_venta.dart';

class ReportSummary {
  ReportSummary({required List<FilaVenta> rows})
      : consideredRows = List.unmodifiable(rows),
        totalSales = rows
            .where((row) => !row.anulada)
            .fold(0, (sum, row) => sum + row.venta),
        totalCollections = rows
            .where((row) => !row.anulada)
            .fold(0, (sum, row) => sum + row.totalAbonos),
        totalReceivable = rows
            .where((row) => !row.anulada)
            .fold(0, (sum, row) => sum + row.saldo);

  final List<FilaVenta> consideredRows;
  final double totalSales;
  final double totalCollections;
  final double totalReceivable;
}

class ReportSummaryCalculator {
  const ReportSummaryCalculator();

  ReportSummary calculate(Iterable<FilaVenta> rows) =>
      ReportSummary(rows: rows.toList(growable: false));
}
