import 'package:flutter/material.dart';

import '../theme/hg_theme.dart';
import 'hg_menu_widgets.dart';

/// Hierarchical period selector: selecting a year limits the available months.
class HgMonthYearSelector extends StatelessWidget {
  const HgMonthYearSelector({
    this.years,
    this.monthsByYear,
    this.selectedYear,
    this.selectedMonth,
    this.onChanged,
    this.hierarchicalOnChanged,
    this.allowAll = false,
    this.initialValue,
    this.decoration,
    this.items,
    this.isExpanded = false,
    this.value,
    this.icon,
    this.dropdownColor,
    this.style,
    super.key,
  });

  final List<int>? years;
  final Map<int, List<int>>? monthsByYear;
  final int? selectedYear;
  final int? selectedMonth;
  final bool allowAll;
  final Function? onChanged;
  final void Function(int? year, int? month)? hierarchicalOnChanged;
  final dynamic initialValue;
  final InputDecoration? decoration;
  final List<DropdownMenuItem>? items;
  final bool isExpanded;
  final dynamic value;
  final Widget? icon;
  final Color? dropdownColor;
  final TextStyle? style;

  static const _months = <String>[
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  @override
  Widget build(BuildContext context) {
    if (years == null || monthsByYear == null) {
      return HgSelectField<dynamic>(
        initialValue: initialValue,
        isExpanded: isExpanded,
        decoration: decoration ?? const InputDecoration(),
        items: (items ?? const <DropdownMenuItem>[])
            .cast<DropdownMenuItem<dynamic>>(),
        onChanged: onChanged == null
            ? null
            : (value) => Function.apply(onChanged!, [value]),
      );
    }
    final availableYears = [...years!]..sort((a, b) => b.compareTo(a));
    final availableMonths = [...(monthsByYear![selectedYear] ?? const <int>[])]
      ..sort((a, b) => b.compareTo(a));
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final year = availableYears.contains(selectedYear) ? selectedYear : null;
    final month =
        availableMonths.contains(selectedMonth) ? selectedMonth : null;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        SizedBox(
          width: narrow ? 130 : 150,
          child: HgSelectField<int?>(
            initialValue: year,
            decoration: InputDecoration(
              labelText: 'Año',
              prefixIcon: Icon(Icons.calendar_today_outlined,
                  color: context.hg.mutedText),
              isDense: true,
            ),
            items: [
              if (allowAll)
                const DropdownMenuItem<int?>(value: null, child: Text('Todos')),
              ...availableYears.map((value) =>
                  DropdownMenuItem<int?>(value: value, child: Text('$value'))),
            ],
            onChanged: (value) => _change(value, null),
          ),
        ),
        SizedBox(
          width: narrow ? 150 : 180,
          child: HgSelectField<int?>(
            initialValue: month,
            enabled: year != null,
            decoration: InputDecoration(
              labelText: 'Mes',
              prefixIcon:
                  Icon(Icons.date_range_outlined, color: context.hg.mutedText),
              isDense: true,
            ),
            items: [
              if (allowAll)
                const DropdownMenuItem<int?>(value: null, child: Text('Todos')),
              ...availableMonths.map((value) => DropdownMenuItem<int?>(
                  value: value, child: Text(_months[value - 1]))),
            ],
            onChanged: year == null ? null : (value) => _change(year, value),
          ),
        ),
      ],
    );
  }

  void _change(int? year, int? month) {
    if (hierarchicalOnChanged != null) {
      hierarchicalOnChanged!(year, month);
    } else if (onChanged != null) {
      Function.apply(onChanged!, [year, month]);
    }
  }
}
