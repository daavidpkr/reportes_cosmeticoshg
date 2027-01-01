import 'package:flutter/material.dart';

import '../../../models/payment_calendar_entry.dart';
import '../../../models/payment_calendar_rules.dart';
import '../../../theme/hg_theme.dart';
import '../../../models/fila_venta.dart';

class CalendarDayCell extends StatelessWidget {
  const CalendarDayCell({
    required this.day,
    required this.entries,
    required this.currentMonth,
    required this.today,
    required this.selected,
    required this.compact,
    this.showEntryText = true,
    required this.onTap,
    this.onAdd,
    super.key,
  });

  final DateTime day;
  final List<PaymentCalendarEntry> entries;
  final bool currentMonth;
  final bool today;
  final bool selected;
  final bool compact;
  final bool showEntryText;
  final VoidCallback onTap;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final weekend = day.weekday >= DateTime.saturday;
    final overdue = dateOnly(day).isBefore(dateOnly(fechaActualEcuador()));
    final colors = context.hg;
    final scheme = Theme.of(context).colorScheme;
    // Quick scheduling and the invoice indicator are independent. Keeping
    // onAdd in this condition used to hide every weekday count on desktop.
    final hasInvoices = entries.isNotEmpty;
    return Semantics(
      button: true,
      label: '${day.day}, ${entries.length} facturas pendientes',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: AnimatedContainer(
          key: ValueKey('calendar-day-${day.toIso8601String()}'),
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.all(compact ? 4 : 8),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: selected
                ? colors.burgundy
                : weekend
                    ? colors.tableHeader
                    : colors.panel,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: selected ? colors.lilac : scheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                child: Container(
                  constraints: BoxConstraints(minWidth: compact ? 20 : 24),
                  padding: EdgeInsets.symmetric(
                      vertical: compact ? 1 : 3, horizontal: compact ? 3 : 5),
                  alignment: Alignment.center,
                  decoration: today
                      ? BoxDecoration(
                          color: selected
                              ? scheme.onPrimary
                              : scheme.secondaryContainer,
                          shape: BoxShape.circle)
                      : null,
                  child: Text('${day.day}',
                      style: TextStyle(
                        color: selected
                            ? scheme.onPrimary
                            : today
                                ? scheme.onSecondaryContainer
                                : currentMonth
                                    ? scheme.onSurface
                                    : scheme.onSurface.withValues(alpha: .52),
                        fontSize: compact ? 12 : 13,
                        fontWeight: FontWeight.w700,
                      )),
                ),
              ),
              if (hasInvoices && !compact)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 22, minHeight: 20),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: overdue
                          ? colors.overdueBackground
                          : colors.warningContainer,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text('${entries.length}',
                        style: TextStyle(
                            color: overdue
                                ? colors.overdueForeground
                                : colors.partialForeground,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              if (hasInvoices && compact)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 18, minHeight: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: overdue
                          ? colors.overdueBackground
                          : colors.warningContainer,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text('${entries.length}',
                        style: TextStyle(
                            color: overdue
                                ? colors.overdueForeground
                                : colors.partialForeground,
                            fontSize: 10,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              if (onAdd != null && !hasInvoices)
                Align(
                  alignment: Alignment.bottomRight,
                  child: IconButton(
                    key: ValueKey('calendar-add-${day.toIso8601String()}'),
                    tooltip: 'Programar factura el ${day.day}',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 30, height: 30),
                    onPressed: onAdd,
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
