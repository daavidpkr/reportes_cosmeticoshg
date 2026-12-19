import 'package:flutter/foundation.dart';

import '../../models/fila_venta.dart';
import '../../services/report_filter_preferences.dart';
import 'report_filter_engine.dart';

class ReportFiltersController extends ChangeNotifier {
  ReportFiltersController({required ReportFilterPreferencesStore preferences})
      : _preferences = preferences;

  final ReportFilterPreferencesStore _preferences;
  String _query = '';
  String _seller = '';
  String _status = 'todos';
  String _paymentTerm = '';
  final Map<String, String> _columnFilters = {};
  String? _sortColumn;
  bool _sortAscending = true;
  String? _userId;
  String? _organizationId;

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

  Future<void> restore({
    required String userId,
    required String organizationId,
    required Iterable<String> validSellers,
  }) async {
    _userId = userId;
    _organizationId = organizationId;
    final saved = await _preferences.load(
      userId: userId,
      organizationId: organizationId,
    );
    if (saved == null) return;

    final validSeller =
        saved.seller.isEmpty || validSellers.contains(saved.seller);
    _query = saved.query;
    _seller = validSeller ? saved.seller : '';
    _status = saved.status;
    _paymentTerm = saved.paymentTerm;
    _columnFilters
      ..clear()
      ..addAll(saved.columnFilters);
    _sortColumn = saved.sortColumn;
    _sortAscending = saved.sortAscending;
    notifyListeners();
    if (!validSeller) await save();
  }

  Future<void> save() async {
    final userId = _userId;
    final organizationId = _organizationId;
    if (userId == null || organizationId == null) return;
    await _preferences.save(
      userId: userId,
      organizationId: organizationId,
      value: ReportFilterPreferences(
        query: _query,
        seller: _seller,
        status: _status,
        paymentTerm: _paymentTerm,
        columnFilters: Map.unmodifiable(_columnFilters),
        sortColumn: _sortColumn,
        sortAscending: _sortAscending,
      ),
    );
  }

  Future<void> clear() async {
    _query = '';
    _seller = '';
    _status = 'todos';
    _paymentTerm = '';
    _columnFilters.clear();
    _sortColumn = null;
    _sortAscending = true;
    notifyListeners();

    final userId = _userId;
    final organizationId = _organizationId;
    if (userId != null && organizationId != null) {
      await _preferences.clear(
        userId: userId,
        organizationId: organizationId,
      );
    }
  }
}
