import 'package:flutter/foundation.dart';

enum ReportDestination {
  sales,
  monthlyCollections,
  clients,
  globalSearch,
  sellers,
  statistics,
  calendar,
  invoiceImport,
  catalogs,
  diagnostics,
  syncCenter,
}

int? mobileNavigationIndex(ReportDestination destination) =>
    switch (destination) {
      ReportDestination.sales => 0,
      ReportDestination.globalSearch => 1,
      ReportDestination.clients => 2,
      ReportDestination.calendar => 3,
      _ => null,
    };

ReportDestination destinationForMobileIndex(int index) => switch (index) {
      1 => ReportDestination.globalSearch,
      2 => ReportDestination.clients,
      3 => ReportDestination.calendar,
      _ => ReportDestination.sales,
    };

bool isPrimaryReportDestination(ReportDestination destination) =>
    mobileNavigationIndex(destination) != null;

class ReportNavigationController extends ChangeNotifier {
  ReportNavigationController({
    ReportDestination initialDestination = ReportDestination.sales,
  }) : _destination = initialDestination;

  ReportDestination _destination;
  final List<ReportDestination> _history = [];

  ReportDestination get destination => _destination;

  List<ReportDestination> get history => List.unmodifiable(_history);

  bool navigate(ReportDestination destination) {
    if (_destination == destination) return false;
    if (isPrimaryReportDestination(destination)) {
      _history.clear();
    } else {
      final previousIndex = _history.lastIndexOf(destination);
      if (previousIndex >= 0) {
        _history.removeRange(previousIndex, _history.length);
      } else if (_history.isEmpty || _history.last != _destination) {
        _history.add(_destination);
      }
    }
    _destination = destination;
    notifyListeners();
    return true;
  }

  bool goBack() {
    if (isPrimaryReportDestination(_destination)) return false;
    _destination =
        _history.isEmpty ? ReportDestination.sales : _history.removeLast();
    notifyListeners();
    return true;
  }

  bool replace(ReportDestination destination) {
    final changed = _destination != destination || _history.isNotEmpty;
    _history.clear();
    _destination = destination;
    if (changed) notifyListeners();
    return changed;
  }
}
