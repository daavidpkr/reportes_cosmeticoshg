import 'package:flutter/foundation.dart';

import '../../models/fila_venta.dart';
import 'report_filter_engine.dart';

class ReportFiltersController extends ChangeNotifier {
  ReportFiltersController();
  String _query = '';
  String _seller = '';
  String _status = 'todos';
  String _paymentTerm = '';
  final Map<String, String> _columnFilters = {};
  String? _sortColumn;
  bool _sortAscending = true;
  String get query => _query;
  String get seller => _seller;
  String get status => _status;
  String get paymentTerm => _paymentTerm;
  Map<String, String> get columnFilters => Map.unmodifiable(_columnFilters);
  String? get sortColumn => _sortColumn;
  bool get sortAscending => _sortAscending;

  ReportFilterCriteria get criteria => ReportFilterCriteria(
        query: _query,
        seller: _seller,
        status: _status,
        paymentTerm: _paymentTerm,
        columnFilters: _columnFilters,
        sortColumn: _sortColumn,
        sortAscending: _sortAscending,
      );

  void setQuery(String value) {
    _query = value;
    notifyListeners();
  }

  void setSeller(String value) {
    _seller = esVendedorAnulado(value) ? '' : value;
    notifyListeners();
  }

  void setStatus(String value) {
    _status = value;
    notifyListeners();
  }

  void setPaymentTerm(String value) {
    _paymentTerm = value;
    notifyListeners();
  }

  void setColumnFilter(String column, String? value) {
    if (value == null || value.trim().isEmpty) {
      _columnFilters.remove(column);
    } else {
      _columnFilters[column] = value.trim();
    }
    notifyListeners();
  }

  void setSort(String column, bool ascending) {
    _sortColumn = column;
    _sortAscending = ascending;
    notifyListeners();
  }

  void clear() {
    _query = '';
    _seller = '';
    _status = 'todos';
    _paymentTerm = '';
    _columnFilters.clear();
    _sortColumn = null;
    _sortAscending = true;
    notifyListeners();
  }
}
