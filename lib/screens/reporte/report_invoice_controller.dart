import '../../models/factura.dart';
import '../../models/fila_venta.dart';
import '../../services/facturas_store.dart';
import '../../services/supabase_reportes_service.dart';
import '../../services/vendedores_store.dart';

abstract interface class ReportSellerSource {
  List<Vendedor> get sellers;
}

class VendedoresStoreInvoiceAdapter implements ReportSellerSource {
  VendedoresStoreInvoiceAdapter(this.store);

  final VendedoresStore store;

  @override
  List<Vendedor> get sellers => store.vendedores;
}

abstract interface class ReportInvoiceService {
  Future<FilaVenta> saveRow(FilaVenta row, String reportName);
  Future<void> reactivateInvoice(
    String reference,
    String sellerCode,
    String reportName,
    int rowNumber,
  );
  Future<void> cancelInvoice(
    String reference,
    InvoiceCancellation cancellation,
    String reportName,
    int rowNumber,
  );
  Future<void> deleteMasterInvoice(String reference);
  Future<Factura?> findCanonical(String reference);
}

class SupabaseReportInvoiceService implements ReportInvoiceService {
  SupabaseReportInvoiceService(this.service);

  final SupabaseReportesService service;

  @override
  Future<FilaVenta> saveRow(FilaVenta row, String reportName) =>
      service.guardarFila(row, reportName);

  @override
  Future<void> reactivateInvoice(
    String reference,
    String sellerCode,
    String reportName,
    int rowNumber,
  ) =>
      service.reactivarFactura(
        referencia: reference,
        codigoVendedor: sellerCode,
        mesReporte: reportName,
        numeroFila: rowNumber,
      );

  @override
  Future<void> cancelInvoice(
    String reference,
    InvoiceCancellation cancellation,
    String reportName,
    int rowNumber,
  ) =>
      service.anularFactura(
        referencia: reference,
        cancellation: cancellation,
        mesReporte: reportName,
        numeroFila: rowNumber,
      );

  @override
  Future<void> deleteMasterInvoice(String reference) =>
      service.eliminarFacturaMaestra(reference);

  @override
  Future<Factura?> findCanonical(String reference) =>
      service.buscarFacturaPorRef(reference);
}

class ReportInvoiceController {
  ReportInvoiceController({
    required this.invoices,
    required this.sellers,
    required this.service,
  });

  final FacturasStore invoices;
  final ReportSellerSource sellers;
  final ReportInvoiceService service;
  final Set<String> _saving = {};

  List<FilaVenta> normalizeRows(List<FilaVenta> rows) {
    final withData = rows.where((row) => row.tieneDatos).toList();
    for (var index = 0; index < withData.length; index++) {
      withData[index].numero = index + 1;
    }
    return [...withData, FilaVenta(numero: withData.length + 1)];
  }

  Future<bool> saveRow(FilaVenta row, String reportName) async {
    return await saveRowConfirmed(row, reportName) != null;
  }

  Future<FilaVenta?> saveRowConfirmed(
    FilaVenta row,
    String reportName,
  ) async {
    if (!row.tieneDatos) return row;
    final identity = row.referencia.trim().isEmpty
        ? 'row:${row.numero}'
        : row.referencia.trim();
    final key = '$reportName:$identity';
    if (!_saving.add(key)) return null;
    try {
      return await service.saveRow(row, reportName);
    } catch (_) {
      return null;
    } finally {
      _saving.remove(key);
    }
  }

  Future<bool> updateSeller(
    List<FilaVenta> rows,
    FilaVenta row,
    String seller,
    String reportName,
  ) {
    final cancelled = row.anulada;
    final canonicalSeller = canonicalSellerCode(seller, sellers.sellers) ??
        (seller.trim().isEmpty || sellers.sellers.isNotEmpty
            ? ''
            : vendedorPersistible(seller));
    return _updateField(rows, row, reportName, () {
      row.vendedor = canonicalSeller;
      if (cancelled) row.operationalStatus = 'cancelled';
    });
  }

  Future<bool> updateNailPolish(
    List<FilaVenta> rows,
    FilaVenta row,
    int count,
    String reportName,
  ) =>
      _updateField(rows, row, reportName, () => row.esmalte = count);

  Future<bool> reactivateSeller(
    List<FilaVenta> rows,
    FilaVenta row,
    String seller,
    String reportName,
  ) async {
    if (!row.anulada) return false;
    final canonical = canonicalSellerCode(seller, sellers.sellers);
    if (canonical == null) return false;
    try {
      await service.reactivateInvoice(
        row.referencia.trim(),
        canonical,
        reportName,
        row.numero,
      );
      row
        ..vendedor = canonical
        ..operationalStatus = 'normal';
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> cancelSeller(
    List<FilaVenta> rows,
    FilaVenta row,
    InvoiceCancellation cancellation,
    String reportName,
  ) async {
    if (row.anulada ||
        cancellation.status != InvoiceOperationalStatus.cancelled) {
      return false;
    }
    final identity = row.referencia.trim().isEmpty
        ? 'row:${row.numero}'
        : row.referencia.trim();
    final key = '$reportName:$identity:cancel';
    if (!_saving.add(key)) return false;
    try {
      await service.cancelInvoice(
          row.referencia.trim(), cancellation, reportName, row.numero);
      row
        ..vendedor = ''
        ..operationalStatus = 'cancelled';
      return true;
    } catch (_) {
      return false;
    } finally {
      _saving.remove(key);
    }
  }

  Future<bool> _updateField(
    List<FilaVenta> rows,
    FilaVenta row,
    String reportName,
    void Function() update,
  ) async {
    final rowSnapshots = rows.map(_copyRow).toList();
    final originalRow = _copyRow(row);
    update();
    final normalized = normalizeRows(rows);
    rows
      ..clear()
      ..addAll(normalized);
    if (await saveRow(row, reportName)) return true;
    _restore(row, originalRow);
    rows
      ..clear()
      ..addAll(rowSnapshots);
    return false;
  }

  Future<bool> completeFromCanonical(FilaVenta row, String reference) async {
    final factura = await service.findCanonical(reference);
    if (factura == null || row.referencia != reference) return false;
    final changed = row.operationalStatus != factura.operationalStatus ||
        row.cliente.isEmpty ||
        row.venta <= 0;
    row.operationalStatus = factura.operationalStatus;
    if (row.cliente.isEmpty || row.venta <= 0) {
      row
        ..cliente = factura.cliente
        ..nombreComercial = factura.nombreComercial
        ..fecha = factura.fecha
        ..numeroFactura = factura.secuencial
        ..venta = factura.total;
    }
    return changed;
  }

  Future<bool> deleteInvoice(
    List<FilaVenta> rows,
    FilaVenta row,
    String reportName,
  ) async {
    await service.deleteMasterInvoice(row.numeroFactura);
    invoices.eliminar(row.numeroFactura);
    final index = rows.indexOf(row);
    if (index == -1) return true;
    rows[index] = FilaVenta(numero: row.numero);
    final normalized = normalizeRows(rows);
    rows
      ..clear()
      ..addAll(normalized);
    return true;
  }

  void _restore(FilaVenta target, FilaVenta source) {
    target
      ..numero = source.numero
      ..referencia = source.referencia
      ..cliente = source.cliente
      ..nombreComercial = source.nombreComercial
      ..fecha = source.fecha
      ..numeroFactura = source.numeroFactura
      ..vendedor = source.vendedor
      ..esmalte = source.esmalte
      ..venta = source.venta
      ..paymentTermDays = source.paymentTermDays
      ..customerId = source.customerId
      ..operationalStatus = source.operationalStatus;
    target.abonos
      ..clear()
      ..addAll(source.abonos.map((abono) => Abono.fromJson(abono.toJson())));
  }

  FilaVenta _copyRow(FilaVenta row) => FilaVenta.fromJson(row.toJson());
}
