class InvoiceSequenceInterval {
  const InvoiceSequenceInterval({required this.start, required this.end});

  final int start;
  final int end;

  int get length => end - start + 1;
}

class InvoiceSequenceCheckResult {
  const InvoiceSequenceCheckResult({
    required this.firstReference,
    required this.lastReference,
    required this.expectedCount,
    required this.foundCount,
    required this.duplicateCount,
    required this.invalidReferences,
    required this.missingIntervals,
    required this.masterWithoutReport,
    required this.reportWithoutMaster,
    required this.duplicateReferences,
    required this.displayWidth,
    required this.checkedAt,
  });

  final String? firstReference;
  final String? lastReference;
  final int expectedCount;
  final int foundCount;
  final int duplicateCount;
  final List<String> invalidReferences;
  final List<InvoiceSequenceInterval> missingIntervals;
  final List<String> masterWithoutReport;
  final List<String> reportWithoutMaster;
  final List<String> duplicateReferences;
  final int displayWidth;
  final DateTime checkedAt;

  int get missingCount =>
      missingIntervals.fold(0, (total, item) => total + item.length);
  bool get isEmpty => foundCount == 0 && invalidReferences.isEmpty;
}

InvoiceSequenceCheckResult invoiceSequenceCheckFromJson(
  Map<String, dynamic> json,
) {
  int integer(Object? value) => int.tryParse(value?.toString() ?? '') ?? 0;
  List<String> strings(Object? value) => value is List
      ? value
          .map((item) => item is Map && item['reference'] != null
              ? '${item['reference']} (${item['count'] ?? 0})'
              : item?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList()
      : const [];
  final intervals = <InvoiceSequenceInterval>[];
  final rawIntervals = json['missing_intervals'];
  if (rawIntervals is List) {
    for (final item in rawIntervals) {
      if (item is! Map) continue;
      final start = int.tryParse(item['start']?.toString() ?? '');
      final end = int.tryParse(item['end']?.toString() ?? '');
      if (start != null && end != null && end >= start) {
        intervals.add(InvoiceSequenceInterval(start: start, end: end));
      }
    }
  }
  return InvoiceSequenceCheckResult(
    firstReference: json['first_reference']?.toString(),
    lastReference: json['last_reference']?.toString(),
    expectedCount: integer(json['expected_count']),
    foundCount: integer(json['found_count']),
    duplicateCount: integer(json['duplicate_count']),
    invalidReferences: strings(json['invalid_references']),
    missingIntervals: intervals,
    masterWithoutReport: strings(json['master_without_report']),
    reportWithoutMaster: strings(json['report_without_master']),
    duplicateReferences: strings(json['duplicate_references']),
    displayWidth: integer(json['display_width']),
    checkedAt: DateTime.tryParse(json['checked_at']?.toString() ?? '') ??
        DateTime.now(),
  );
}

String formatInvoiceSequence(int value, int width) =>
    value.toString().padLeft(width < 1 ? 1 : width, '0');

InvoiceSequenceCheckResult analyzeInvoiceReferences({
  required Iterable<String> masterReferences,
  Iterable<String> reportReferences = const [],
  DateTime? checkedAt,
}) {
  final refs = masterReferences.map((value) => value.trim()).toList();
  final valid = <int, List<String>>{};
  final invalid = <String>[];
  var width = 1;
  for (final reference in refs) {
    final value = int.tryParse(reference);
    if (reference.isEmpty ||
        value == null ||
        !RegExp(r'^\d+$').hasMatch(reference)) {
      invalid.add(reference);
      continue;
    }
    width = width < reference.length ? reference.length : width;
    valid.putIfAbsent(value, () => <String>[]).add(reference);
  }
  final numbers = valid.keys.toList()..sort();
  final intervals = <InvoiceSequenceInterval>[];
  for (var index = 1; index < numbers.length; index++) {
    final previous = numbers[index - 1];
    final current = numbers[index];
    if (current > previous + 1) {
      intervals
          .add(InvoiceSequenceInterval(start: previous + 1, end: current - 1));
    }
  }
  final reportSet = reportReferences.map((value) => value.trim()).toSet();
  final masterSet = refs.toSet();
  return InvoiceSequenceCheckResult(
    firstReference: numbers.isEmpty ? null : valid[numbers.first]!.first,
    lastReference: numbers.isEmpty ? null : valid[numbers.last]!.first,
    expectedCount: numbers.isEmpty ? 0 : numbers.last - numbers.first + 1,
    foundCount: numbers.length,
    duplicateCount:
        valid.values.fold(0, (sum, values) => sum + values.length - 1),
    invalidReferences: invalid,
    missingIntervals: intervals,
    masterWithoutReport: masterSet.difference(reportSet).toList()..sort(),
    reportWithoutMaster: reportSet.difference(masterSet).toList()..sort(),
    duplicateReferences: [
      for (final entry in valid.entries)
        if (entry.value.length > 1)
          '${formatInvoiceSequence(entry.key, width)} (${entry.value.length})',
    ],
    displayWidth: width,
    checkedAt: checkedAt ?? DateTime.now(),
  );
}

List<int> expandInvoiceSequenceInterval(
  InvoiceSequenceInterval interval, {
  int limit = 500,
}) {
  final length = interval.length;
  if (length > limit) return const [];
  return List<int>.generate(length, (index) => interval.start + index);
}
