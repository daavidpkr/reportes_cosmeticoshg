import 'package:flutter/foundation.dart';

import '../../models/payment_calendar_entry.dart';
import '../../models/payment_calendar_rules.dart';
import '../../models/fila_venta.dart';
import '../../services/payment_calendar_repository.dart';

class PaymentCalendarController extends ChangeNotifier {
  PaymentCalendarController(
      {required this.repository,
      DateTime? initialMonth,
      DateTime? initialDate,
      DateTime Function()? todayProvider})
      : _todayProvider = todayProvider ?? fechaActualEcuador,
        visibleMonth = DateTime((initialMonth ?? fechaActualEcuador()).year,
            (initialMonth ?? fechaActualEcuador()).month),
        selectedDay = initialDate == null ? null : dateOnly(initialDate);

  final PaymentCalendarDataSource repository;
  final DateTime Function() _todayProvider;
  DateTime visibleMonth;
  DateTime? selectedDay;
  bool loading = false;
  String? error;
  List<PaymentCalendarEntry> entries = const [];
  Map<int, List<int>> availableMonthsByYear = const {};
  Map<DateTime, List<PaymentCalendarEntry>> _grouped = const {};
  final Map<String, List<PaymentCalendarEntry>> _cache = {};
  Future<void>? _activeLoad;
  String? _loadedKey;
  int _loadGeneration = 0;
  bool _autoSelectOnLoad = false;

  Map<DateTime, List<PaymentCalendarEntry>> get grouped => _grouped;
  String get _key => '${visibleMonth.year}-${visibleMonth.month}';
  String? get loadedMonthKey => _loadedKey;

  Future<void> load({bool refresh = false}) {
    final operation = _load(refresh: refresh);
    _activeLoad = operation;
    return operation.whenComplete(() {
      if (identical(_activeLoad, operation)) _activeLoad = null;
    });
  }

  Future<void> _load({required bool refresh}) async {
    final generation = ++_loadGeneration;
    if (refresh || availableMonthsByYear.isEmpty) {
      await _loadAvailableMonths();
    }
    final requestedKey = _key;
    if (!refresh && _cache.containsKey(requestedKey)) {
      _setEntries(_cache[requestedKey]!);
      _loadedKey = requestedKey;
      _ensureSelection();
      error = null;
      notifyListeners();
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      final loaded = await repository.listMonth(visibleMonth);
      _cache[requestedKey] = loaded;
      if (generation == _loadGeneration && requestedKey == _key) {
        _setEntries(loaded);
        _loadedKey = requestedKey;
        _ensureSelection();
      }
    } catch (_) {
      if (generation != _loadGeneration) return;
      error = 'No fue posible cargar el calendario. Inténtalo nuevamente.';
    } finally {
      if (generation == _loadGeneration) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadAvailableMonths() async {
    final source = repository;
    if (source is CalendarAvailableMonthsDataSource) {
      try {
        availableMonthsByYear =
            await (source as CalendarAvailableMonthsDataSource)
                .listAvailablePaymentMonths();
        notifyListeners();
        return;
      } catch (_) {
        // Older deployments may not expose the optional RPC yet. The loaded
        // month remains a useful local fallback and the calendar stays usable.
      }
    }
    final fallback = <int, Set<int>>{};
    for (final entry in entries) {
      fallback
          .putIfAbsent(entry.reminderDate.year, () => <int>{})
          .add(entry.reminderDate.month);
    }
    availableMonthsByYear = {
      for (final item in fallback.entries) item.key: item.value.toList()..sort()
    };
  }

  Future<void> moveMonth(int offset) async {
    await selectMonth(DateTime(visibleMonth.year, visibleMonth.month + offset));
  }

  Future<void> today() async {
    final now = dateOnly(_todayProvider());
    await selectMonth(DateTime(now.year, now.month), explicitDay: now);
  }

  Future<void> selectMonth(DateTime month, {DateTime? explicitDay}) async {
    visibleMonth = DateTime(month.year, month.month);
    selectedDay = explicitDay == null ? null : dateOnly(explicitDay);
    _autoSelectOnLoad = true;
    // Do not let a previous month's rows remain visible during a new load.
    entries = const [];
    _grouped = const {};
    _loadedKey = null;
    await load();
  }

  void select(DateTime day) {
    selectedDay = dateOnly(day);
    notifyListeners();
  }

  Future<bool> update(
      PaymentCalendarEntry entry, DateTime date, String comment) async {
    try {
      final saved = await repository.updateReminder(
          entry: entry, reminderDate: date, comment: comment);
      _cache.clear();
      final updated =
          entries.where((item) => item.reminderId != entry.reminderId).toList();
      if (saved.reminderDate.year == visibleMonth.year &&
          saved.reminderDate.month == visibleMonth.month) {
        updated.add(saved);
      }
      _setEntries(updated);
      _cache[_key] = entries;
      await _loadAvailableMonths();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> scheduleInvoice(String facturaId, DateTime day) async {
    if (repository is! CalendarInvoiceSchedulingDataSource) return false;
    try {
      await (repository as CalendarInvoiceSchedulingDataSource)
          .scheduleInvoice(facturaId: facturaId, date: day);
      _cache.clear();
      await load(refresh: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> recordPayment(PaymentCalendarEntry entry, double amount,
      {String comment = '',
      int? receiptNumber,
      String paymentMethod = 'efectivo',
      String? checkNumber,
      String? bankId,
      DateTime? checkDate,
      bool payInFull = false,
      DateTime? paymentDate}) async {
    if (repository is! CalendarPaymentDataSource) return false;
    final paymentRepository = repository as CalendarPaymentDataSource;
    try {
      await paymentRepository.recordPayment(
          entry: entry,
          amount: amount,
          comment: comment,
          receiptNumber: receiptNumber,
          paymentMethod: paymentMethod,
          checkNumber: checkNumber,
          bankId: bankId,
          checkDate: checkDate,
          payInFull: payInFull,
          paymentDate: paymentDate ?? fechaActualEcuador());
      _cache.clear();
      try {
        await load(refresh: true);
      } catch (_) {
        // Refresh is best effort after a canonical write.
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> payInFull(PaymentCalendarEntry entry) async {
    return recordPayment(entry, entry.balance, payInFull: true);
  }

  void _setEntries(List<PaymentCalendarEntry> value) {
    entries = value;
    _grouped = entriesByDay(value);
  }

  void _ensureSelection() {
    if (!_autoSelectOnLoad && selectedDay == null) return;
    final today = dateOnly(_todayProvider());
    if (selectedDay != null &&
        selectedDay!.year == visibleMonth.year &&
        selectedDay!.month == visibleMonth.month) {
      _autoSelectOnLoad = false;
      return;
    }
    if (visibleMonth.year == today.year && visibleMonth.month == today.month) {
      selectedDay = today;
      _autoSelectOnLoad = false;
      return;
    }
    final firstWithEntries = entries
        .map((entry) => dateOnly(entry.reminderDate))
        .where((day) =>
            day.year == visibleMonth.year && day.month == visibleMonth.month)
        .toList()
      ..sort();
    selectedDay = firstWithEntries.isEmpty
        ? DateTime(visibleMonth.year, visibleMonth.month)
        : firstWithEntries.first;
    _autoSelectOnLoad = false;
  }
}
