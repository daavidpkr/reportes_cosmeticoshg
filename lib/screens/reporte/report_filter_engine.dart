import '../../models/fila_venta.dart';
import '../../models/invoice_status.dart';

/// Criterios explícitos usados para filtrar y ordenar las filas del reporte.
class ReportFilterCriteria {
  const ReportFilterCriteria({
    this.query = '',
    this.seller = '',
    this.status = 'todos',
    this.paymentTerm = '',
    this.columnFilters = const <String, String>{},
    this.sortColumn,
    this.sortAscending = true,
    this.cancelledSellerOption = 'ANULADA',
  });

  final String query;
  final String seller;
  final String status;
  final String paymentTerm;
  final Map<String, String> columnFilters;
  final String? sortColumn;
  final bool sortAscending;
  final String cancelledSellerOption;
}

/// Motor puro para búsqueda, filtros y orden de filas de reportes.
class ReportFilterEngine {
  const ReportFilterEngine();

  List<MapEntry<int, FilaVenta>> filter({
    required List<FilaVenta> rows,
    required ReportFilterCriteria criteria,
  }) {
    final terms = criteria.query
        .split(',')
        .map(normalizeSearch)
        .where((value) => value.isNotEmpty)
        .toList(growable: false);

    final result = rows.asMap().entries.where((item) {
      if (terms.isEmpty) return true;
      final searchable = normalizeSearch([
        item.value.referencia,
        item.value.numeroFactura,
        item.value.cliente,
        item.value.nombreComercial,
        item.value.vendedor,
      ].join(' '));
      return terms.any(searchable.contains);
    }).where((item) {
      final row = item.value;
      if (esVendedorAnulado(criteria.seller)) return false;
      if (criteria.seller.isNotEmpty &&
          row.vendedor.trim().toUpperCase() !=
              criteria.seller.trim().toUpperCase()) {
        return false;
      }
      if (criteria.paymentTerm == 'sin_establecer' &&
          row.paymentTermDays != null) {
        return false;
      }
      if (criteria.paymentTerm.isNotEmpty &&
          criteria.paymentTerm != 'sin_establecer' &&
          row.paymentTermDays?.toString() != criteria.paymentTerm) {
        return false;
      }
      final status = invoiceStatus(row);
      return switch (criteria.status) {
        'pagados' => status == InvoiceStatus.paid,
        // "Pendientes" is the existing broad bucket: it keeps the historical
        // behavior and includes rows that are later refined as abono/vencida.
        'pendientes' => row.tieneDatos && !row.pagada && !row.anulada,
        'abonos' => status == InvoiceStatus.partial,
        'vencidas' => status == InvoiceStatus.overdue,
        'anuladas' => status == InvoiceStatus.cancelled,
        _ => true,
      };
    }).where((item) {
      final row = item.value;
      return criteria.columnFilters.entries.every((entry) {
        final value = normalizeSearch(valueText(row, entry.key));
        final columnTerms = entry.value
            .split(',')
            .map(normalizeSearch)
            .where((term) => term.isNotEmpty);
        return columnTerms.isEmpty || columnTerms.any(value.contains);
      });
    }).toList();

    final column = criteria.sortColumn;
    if (column != null) {
      result.sort((a, b) {
        if (!a.value.tieneDatos && b.value.tieneDatos) return 1;
        if (a.value.tieneDatos && !b.value.tieneDatos) return -1;
        final left = orderValue(a.value, column);
        final right = orderValue(b.value, column);
        final comparison = column == 'referencia'
            ? _compareInvoiceReferences(left.toString(), right.toString())
            : left is num && right is num
                ? left.compareTo(right)
                : left.toString().toLowerCase().compareTo(
                      right.toString().toLowerCase(),
                    );
        return criteria.sortAscending ? comparison : -comparison;
      });
    }
    return result;
  }

  static String normalizeSearch(String value) {
    const accented = 'áéíóúüñÁÉÍÓÚÜÑ';
    const plain = 'aeiouunAEIOUUN';
    var result = value.trim().toLowerCase();
    for (var index = 0; index < accented.length; index++) {
      result = result.replaceAll(accented[index], plain[index]);
    }
    return result.replaceAll(RegExp(r'\s+'), ' ');
  }

  static String valueText(FilaVenta row, String column) => switch (column) {
        'nro' => '${row.numero}',
        'referencia' => row.referencia,
        'cliente' => row.cliente,
        'nombre' => row.nombreComercial,
        'fecha' => row.fecha,
        'factura' => row.numeroFactura,
        'vendedor' => row.vendedor,
        'esmalte' => '${row.esmalte}',
        'venta' => row.venta.toStringAsFixed(2),
        'abono1' => row.abonos[0].valor.toStringAsFixed(2),
        'abono2' => row.abonos[1].valor.toStringAsFixed(2),
        'totalAbono' => row.totalAbonos.toStringAsFixed(2),
        'saldo' => row.saldo.toStringAsFixed(2),
        _ => '',
      };

  static Object orderValue(FilaVenta row, String column) => switch (column) {
        'nro' => row.numero,
        'referencia' => row.referencia,
        'factura' => int.tryParse(row.numeroFactura) ?? row.numeroFactura,
        'fecha' => _dateOrderValue(row.fecha),
        'esmalte' => row.esmalte,
        'venta' => row.venta,
        'abono1' => row.abonos[0].valor,
        'abono2' => row.abonos[1].valor,
        'totalAbono' => row.totalAbonos,
        'saldo' => row.saldo,
        _ => valueText(row, column),
      };

  static Object _dateOrderValue(String value) {
    final parts = RegExp(r'^(\d{1,4})[-/](\d{1,2})[-/](\d{1,4})')
        .firstMatch(value.trim());
    if (parts == null) return value;
    final first = int.tryParse(parts.group(1)!) ?? 0;
    final month = int.tryParse(parts.group(2)!) ?? 0;
    final third = int.tryParse(parts.group(3)!) ?? 0;
    final year = parts.group(1)!.length == 4 ? first : third;
    final day = parts.group(1)!.length == 4 ? third : first;
    return year * 10000 + month * 100 + day;
  }
}

/// Cuenta únicamente facturas materializadas; las filas vacías son posiciones
/// reservadas del reporte y no forman parte del universo visible.
int reportDataRowCount(Iterable<FilaVenta> rows) =>
    rows.where((row) => row.tieneDatos).length;

int _compareInvoiceReferences(String left, String right) {
  final leftValue = BigInt.tryParse(left.trim());
  final rightValue = BigInt.tryParse(right.trim());
  if (leftValue != null && rightValue != null) {
    final numeric = leftValue.compareTo(rightValue);
    if (numeric != 0) return numeric;
  } else if (leftValue != null) {
    return -1;
  } else if (rightValue != null) {
    return 1;
  }
  return left.trim().compareTo(right.trim());
}
