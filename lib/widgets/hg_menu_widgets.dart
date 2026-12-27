import 'package:flutter/material.dart';

import '../theme/hg_theme.dart';

/// Shared menu metrics used by navigation menus, action menus and selectors.
/// The actual values mirror the approved HTML reference and are resolved by
/// ThemeData so light mode never inherits dark-only surfaces.
abstract final class HgMenuMetrics {
  static const outerRadius = 16.0;
  static const optionRadius = 10.0;
  static const optionHeight = 42.0;
  static const navigationHeight = 48.0;
  static const iconSize = 18.0;
  static const iconBox = 34.0;
  static const maxListHeight = 236.0;
}

class HgMenuOption extends StatelessWidget {
  const HgMenuOption({
    required this.icon,
    required this.label,
    this.destructive = false,
    this.selected = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool destructive;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = destructive
        ? colors.error
        : selected
            ? colors.onPrimary
            : colors.onSurface;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: HgMenuMetrics.optionHeight),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: selected
                  ? Colors.black.withValues(alpha: .16)
                  : colors.secondaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SizedBox(
              width: HgMenuMetrics.iconBox,
              height: HgMenuMetrics.iconBox,
              child:
                  Icon(icon, size: HgMenuMetrics.iconSize, color: foreground),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (selected) Icon(Icons.check, size: 18, color: foreground),
        ],
      ),
    );
  }
}

/// A common PopupMenuButton shell. Existing callbacks and item builders stay
/// in the screen that owns the real feature; this class only standardizes the
/// opening surface and accessibility label.
class HgActionMenuButton<T> extends StatelessWidget {
  const HgActionMenuButton({
    required this.itemBuilder,
    this.onSelected,
    this.tooltip,
    this.icon,
    this.child,
    this.constraints,
    super.key,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final String? tooltip;
  final Widget? icon;
  final Widget? child;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
        tooltip: tooltip,
        onSelected: onSelected,
        itemBuilder: itemBuilder,
        constraints: constraints,
        icon: icon,
        child: child,
      );
}

/// Shared form-field shell for real, data-backed selectors. It deliberately
/// delegates selection and keyboard behavior to Flutter's native field.
class HgSelectField<T> extends StatelessWidget {
  const HgSelectField({
    required this.items,
    required this.onChanged,
    this.initialValue,
    this.value,
    this.decoration = const InputDecoration(),
    this.isExpanded = true,
    this.icon,
    this.hint,
    this.selectedItemBuilder,
    this.validator,
    this.enabled = true,
    super.key,
  });

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final T? initialValue;
  final T? value;
  final InputDecoration decoration;
  final bool isExpanded;
  final Widget? icon;
  final Widget? hint;
  final DropdownButtonBuilder? selectedItemBuilder;
  final FormFieldValidator<T>? validator;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final selected = value ?? initialValue;
    final menuItems = items
        .map(
          (item) => DropdownMenuItem<T>(
            value: item.value,
            enabled: item.enabled,
            alignment: item.alignment,
            child: Row(
              children: [
                Expanded(child: item.child),
                if (item.value == selected)
                  Icon(Icons.check, size: 18, color: context.hg.plum),
              ],
            ),
          ),
        )
        .toList();
    return DropdownButtonFormField<T>(
      initialValue: selected,
      items: menuItems,
      onChanged: enabled ? onChanged : null,
      isExpanded: isExpanded,
      icon: icon,
      hint: hint,
      selectedItemBuilder: selectedItemBuilder ??
          (_) => items.map((item) => item.child).toList(),
      menuMaxHeight: HgMenuMetrics.maxListHeight,
      validator: validator,
      decoration: decoration,
    );
  }
}

class HgSelectButton<T> extends StatelessWidget {
  const HgSelectButton({
    required this.items,
    required this.onChanged,
    this.value,
    this.isExpanded = false,
    this.isDense = false,
    this.icon,
    this.hint,
    this.underline,
    this.dropdownColor,
    this.style,
    this.selectedItemBuilder,
    super.key,
  });

  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final T? value;
  final bool isExpanded;
  final bool isDense;
  final Widget? icon;
  final Widget? hint;
  final Widget? underline;
  final Color? dropdownColor;
  final TextStyle? style;
  final DropdownButtonBuilder? selectedItemBuilder;

  @override
  Widget build(BuildContext context) {
    final menuItems = items
        .map(
          (item) => DropdownMenuItem<T>(
            value: item.value,
            enabled: item.enabled,
            alignment: item.alignment,
            child: Row(
              children: [
                Expanded(child: item.child),
                if (item.value == value)
                  Icon(Icons.check, size: 18, color: context.hg.plum),
              ],
            ),
          ),
        )
        .toList();
    return DropdownButton<T>(
      value: value,
      items: menuItems,
      onChanged: onChanged,
      isExpanded: isExpanded,
      isDense: isDense,
      icon: icon,
      hint: hint,
      underline: underline,
      dropdownColor: dropdownColor,
      style: style,
      menuMaxHeight: HgMenuMetrics.maxListHeight,
      selectedItemBuilder: selectedItemBuilder ??
          (_) => items.map((item) => item.child).toList(),
    );
  }
}
