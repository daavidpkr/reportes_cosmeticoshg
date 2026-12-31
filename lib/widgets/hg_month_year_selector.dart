import 'package:flutter/material.dart';

import '../theme/hg_theme.dart';
import 'hg_menu_widgets.dart';

/// Selector de período en un solo campo: primero el año, luego sus meses.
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
    final label = _label();
    final base = decoration ?? const InputDecoration(isDense: true);
    return Builder(
      builder: (fieldContext) => Semantics(
        button: true,
        label: '${base.labelText ?? 'Reporte'}: $label',
        child: InkWell(
          borderRadius: BorderRadius.circular(HgMenuMetrics.outerRadius),
          onTap: () => _open(fieldContext),
          child: InputDecorator(
            decoration: base.copyWith(
              labelText: base.labelText ?? 'Reporte',
              prefixIcon: base.prefixIcon ??
                  Icon(Icons.calendar_today_outlined,
                      color: context.hg.mutedText, size: 19),
              suffixIcon: Icon(Icons.keyboard_arrow_down_rounded,
                  color: context.hg.plum),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(label,
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ),
    );
  }

  String _label() {
    if (selectedYear == null) {
      return allowAll ? 'Todos los años' : 'Seleccionar';
    }
    if (selectedMonth == null) {
      return allowAll ? 'Todo el año $selectedYear' : '$selectedYear';
    }
    return '${_months[selectedMonth! - 1]} $selectedYear';
  }

  Future<void> _open(BuildContext fieldContext) async {
    final field = fieldContext.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(fieldContext)
        .overlay!
        .context
        .findRenderObject()! as RenderBox;
    final origin = field.localToGlobal(Offset.zero, ancestor: overlay);
    final width = field.size.width < 250 ? 250.0 : field.size.width;
    final result = await showMenu<_Period>(
      context: fieldContext,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(
            origin.dx, origin.dy + field.size.height + 6, field.size.width, 0),
        Offset.zero & overlay.size,
      ),
      constraints:
          BoxConstraints(minWidth: width, maxWidth: width, maxHeight: 340),
      menuPadding: const EdgeInsets.symmetric(vertical: 6),
      items: [
        _PeriodMenu(
          monthsByYear: {
            for (final year in years!) year: monthsByYear![year] ?? const []
          },
          selectedYear: selectedYear,
          selectedMonth: selectedMonth,
          allowAll: allowAll,
        )
      ],
    );
    if (result != null) _change(result.year, result.month);
  }

  void _change(int? year, int? month) {
    if (hierarchicalOnChanged != null) {
      hierarchicalOnChanged!(year, month);
    } else if (onChanged != null) {
      Function.apply(onChanged!, [year, month]);
    }
  }
}

class _Period {
  const _Period(this.year, this.month);
  final int? year;
  final int? month;
}

class _PeriodMenu extends PopupMenuEntry<_Period> {
  const _PeriodMenu(
      {required this.monthsByYear,
      required this.selectedYear,
      required this.selectedMonth,
      required this.allowAll});
  final Map<int, List<int>> monthsByYear;
  final int? selectedYear;
  final int? selectedMonth;
  final bool allowAll;
  @override
  double get height => 200;
  @override
  bool represents(_Period? value) => false;
  @override
  State<_PeriodMenu> createState() => _PeriodMenuState();
}

class _PeriodMenuState extends State<_PeriodMenu> {
  int? _year;
  void _pick(int? year, int? month) =>
      Navigator.pop(context, _Period(year, month));
  @override
  Widget build(BuildContext context) {
    final years = widget.monthsByYear.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    final months = [...?widget.monthsByYear[_year]]
      ..sort((a, b) => b.compareTo(a));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          const SizedBox(height: 5),
          if (_year == null) ...[
            if (widget.allowAll)
              _row('Todos los años', widget.selectedYear == null,
                  () => _pick(null, null)),
            for (final year in years)
              _row('$year', widget.selectedYear == year,
                  () => setState(() => _year = year),
                  detail: '${widget.monthsByYear[year]!.length} meses',
                  arrow: true),
          ] else ...[
            if (widget.allowAll)
              _row(
                  'Todo el año $_year',
                  widget.selectedYear == _year && widget.selectedMonth == null,
                  () => _pick(_year, null)),
            for (final month in months)
              _row(
                  HgMonthYearSelector._months[month - 1],
                  widget.selectedYear == _year && widget.selectedMonth == month,
                  () => _pick(_year, month)),
          ],
        ],
      ),
    );
  }

  Widget _header() => Material(
      color: const Color(0xFF7A1F3D),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: _year == null ? null : () => setState(() => _year = null),
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(children: [
              if (_year != null)
                const Icon(Icons.chevron_left, size: 18, color: Colors.white),
              Expanded(
                  child: Text(
                      _year == null ? 'Elige el año' : '$_year · elige el mes',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700))),
            ])),
      ));
  Widget _row(String label, bool selected, VoidCallback onTap,
          {String? detail, bool arrow = false}) =>
      Material(
        color: selected ? const Color(0xFF7A1F3D) : Colors.transparent,
        borderRadius: BorderRadius.circular(HgMenuMetrics.optionRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(HgMenuMetrics.optionRadius),
          onTap: onTap,
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    Expanded(
                        child: Text(label,
                            style: TextStyle(
                                color: selected
                                    ? Colors.white
                                    : Theme.of(context).colorScheme.onSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.w500))),
                    if (detail != null)
                      Text(detail,
                          style: TextStyle(
                              color: selected
                                  ? Colors.white
                                  : context.hg.mutedText,
                              fontSize: 12)),
                    if (arrow)
                      const Icon(Icons.chevron_right,
                          size: 20, color: Color(0xFFC9A8D4))
                    else if (selected)
                      const Icon(Icons.check, size: 18, color: Colors.white),
                  ]))),
        ),
      );
}
