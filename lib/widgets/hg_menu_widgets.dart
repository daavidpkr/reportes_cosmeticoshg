import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Medidas compartidas por todos los menús y listas de la aplicación.
abstract final class HgMenuMetrics {
  static const outerRadius = 16.0;
  static const optionRadius = 10.0;
  static const optionHeight = 42.0;
  static const navigationHeight = 48.0;
  static const iconSize = 18.0;
  static const iconBox = 34.0;
  static const maxListHeight = 236.0;
}

abstract final class _HgMenuColors {
  static bool dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color surface(BuildContext context) =>
      dark(context) ? const Color(0xFF251C26) : Colors.white;
  static Color border(BuildContext context) =>
      dark(context) ? const Color(0xFF5D465B) : const Color(0xFFD9C9D6);
  static Color text(BuildContext context) =>
      dark(context) ? const Color(0xFFF5EFF4) : const Color(0xFF261D25);
  static Color icon(BuildContext context) =>
      dark(context) ? const Color(0xFFC9A8D4) : const Color(0xFF7A1F3D);
  static Color iconBox(BuildContext context) =>
      dark(context) ? const Color(0xFF3A293E) : const Color(0xFFF1E7F0);
  static Color selected(BuildContext context) =>
      dark(context) ? const Color(0xFF4A2338) : const Color(0xFFF3DFE7);
  static Color danger(BuildContext context) =>
      dark(context) ? const Color(0xFFFF8A9C) : const Color(0xFFC62848);
}

class HgMenuHeader<T> extends PopupMenuEntry<T> {
  const HgMenuHeader(this.title, {super.key});
  final String title;

  @override
  double get height => 44;
  @override
  bool represents(T? value) => false;
  @override
  State<HgMenuHeader<T>> createState() => _HgMenuHeaderState<T>();
}

class _HgMenuHeaderState<T> extends State<HgMenuHeader<T>> {
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(6, 0, 6, 5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF7A1F3D), Color(0xFF3D1A4A)],
          ),
        ),
        child: Text(widget.title,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700)),
      );
}

class HgMenuOption extends StatelessWidget {
  const HgMenuOption({
    required this.icon,
    required this.label,
    this.destructive = false,
    this.selected = false,
    this.compact = false,
    super.key,
  });
  final IconData icon;
  final String label;
  final bool destructive;
  final bool selected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final foreground = destructive
        ? _HgMenuColors.danger(context)
        : selected
            ? Colors.white
            : _HgMenuColors.text(context);
    final iconColor = destructive
        ? _HgMenuColors.danger(context)
        : selected
            ? Colors.white
            : _HgMenuColors.icon(context);
    return Semantics(
      selected: selected,
      child: Container(
        constraints: BoxConstraints(
            minHeight: compact
                ? HgMenuMetrics.optionHeight
                : HgMenuMetrics.navigationHeight),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF7A1F3D) : null,
          borderRadius: BorderRadius.circular(HgMenuMetrics.optionRadius),
        ),
        child: Row(children: [
          if (compact)
            Icon(icon, size: HgMenuMetrics.iconSize, color: iconColor)
          else
            Container(
              width: HgMenuMetrics.iconBox,
              height: HgMenuMetrics.iconBox,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.black.withValues(alpha: .26)
                    : _HgMenuColors.iconBox(context),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: HgMenuMetrics.iconSize, color: iconColor),
            ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(label,
                style: TextStyle(
                    color: foreground,
                    fontSize: compact ? 13.5 : 14,
                    fontWeight: compact ? FontWeight.w500 : FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

class HgMenuItem<T> extends PopupMenuItem<T> {
  HgMenuItem({
    required IconData icon,
    required String label,
    this.checked = false,
    bool destructive = false,
    bool compact = false,
    super.value,
    super.onTap,
    super.key,
  }) : super(
          height: compact
              ? HgMenuMetrics.optionHeight
              : HgMenuMetrics.navigationHeight,
          padding: EdgeInsets.zero,
          child: HgMenuOption(
            icon: icon,
            label: label,
            selected: checked,
            destructive: destructive,
            compact: compact,
          ),
        );
  final bool checked;
}

class HgDotLabel extends StatelessWidget {
  const HgDotLabel(this.label, this.color, {super.key});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 9),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ]);
}

class HgActionMenuButton<T> extends StatefulWidget {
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
  State<HgActionMenuButton<T>> createState() => _HgActionMenuButtonState<T>();
}

class _HgActionMenuButtonState<T> extends State<HgActionMenuButton<T>> {
  final _link = LayerLink();
  final _focusNode = FocusNode();
  OverlayEntry? _entry;
  ModalRoute<dynamic>? _route;
  bool _up = false;

  void _close() {
    _entry?.remove();
    _entry = null;
    // ignore: deprecated_member_use
    _route?.removeScopedWillPopCallback(_handlePop);
    _route = null;
  }

  Future<bool> _handlePop() async {
    if (_entry == null) return true;
    _close();
    return false;
  }

  void _toggle() {
    if (_entry != null) return _close();
    final render = context.findRenderObject() as RenderBox?;
    if (render == null) return;
    final originGlobal = render.localToGlobal(Offset.zero);
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null || !overlayBox.hasSize) return;
    final origin = overlayBox.globalToLocal(originGlobal);
    final top = origin.dy;
    final bottom = top + render.size.height;
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final overlaySize = overlayBox.size;
    final safeTopLeft = Offset(safe.left + 12, safe.top + 12);
    final safeBottomRight = Offset(
        overlaySize.width - safe.right - 12, screen.height - safe.bottom - 12);
    final viewportLeft = safeTopLeft.dx;
    final viewportRight = safeBottomRight.dx;
    final viewportTop = safeTopLeft.dy;
    final viewportBottom = safeBottomRight.dy;
    final availableViewportWidth =
        (viewportRight - viewportLeft).clamp(0.0, double.infinity).toDouble();
    if (availableViewportWidth <= 0) return;
    final minimumWidth = availableViewportWidth.clamp(0.0, 160.0).toDouble();
    final width =
        (widget.constraints?.maxWidth ?? widget.constraints?.minWidth ?? 260.0)
            .clamp(minimumWidth, availableViewportWidth)
            .toDouble();
    final preferredLeft = origin.dx;
    final menuLeft =
        preferredLeft.clamp(viewportLeft, viewportRight - width).toDouble();
    final preferredTop = bottom + 6;
    final spaceBelow =
        (viewportBottom - preferredTop).clamp(1.0, double.infinity).toDouble();
    final spaceAbove =
        (top - 6 - viewportTop).clamp(1.0, double.infinity).toDouble();
    _up = spaceBelow < HgMenuMetrics.maxListHeight;
    final maxHeight = (_up ? spaceAbove : spaceBelow)
        .clamp(1.0, HgMenuMetrics.maxListHeight)
        .toDouble();
    final preferredMenuTop = _up ? top - 6 - maxHeight : preferredTop;
    final menuTop =
        preferredMenuTop.clamp(viewportTop, viewportBottom - 1).toDouble();
    _entry = OverlayEntry(
        builder: (context) => _MenuOverlay<T>(
              link: _link,
              focusNode: _focusNode,
              up: _up,
              width: width,
              menuOffset: Offset(menuLeft, menuTop),
              maxHeight: maxHeight,
              entries: widget.itemBuilder(context),
              onSelected: (value) {
                _close();
                widget.onSelected?.call(value);
              },
              onClose: _close,
            ));
    Overlay.of(context, rootOverlay: true).insert(_entry!);
    _route = ModalRoute.of(context);
    // ignore: deprecated_member_use
    _route?.addScopedWillPopCallback(_handlePop);
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CompositedTransformTarget(
        link: _link,
        child: Tooltip(
          message: widget.tooltip ?? '',
          preferBelow: true,
          child: InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(10),
            child: widget.child ??
                IconButton(
                    onPressed: _toggle,
                    icon: widget.icon ?? const Icon(Icons.more_vert)),
          ),
        ),
      );
}

class _MenuOverlay<T> extends StatelessWidget {
  const _MenuOverlay(
      {required this.link,
      required this.focusNode,
      required this.entries,
      required this.onSelected,
      required this.onClose,
      required this.up,
      required this.width,
      required this.menuOffset,
      required this.maxHeight});
  final LayerLink link;
  final FocusNode focusNode;
  final List<PopupMenuEntry<T>> entries;
  final ValueChanged<T> onSelected;
  final VoidCallback onClose;
  final bool up;
  final double width;
  final Offset menuOffset;
  final double maxHeight;

  Widget _entry(BuildContext context, PopupMenuEntry<T> entry) {
    if (entry is PopupMenuDivider) {
      return Container(
          height: 1,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          color: const Color(0xFF493A49));
    }
    if (entry is HgMenuHeader<T>) return entry;
    final item = entry as PopupMenuItem<T>;
    final selected = item is CheckedPopupMenuItem<T> && item.checked;
    final child = item.child;
    final normalizedChild =
        child is ListTile && child.leading is Icon && child.title is Text
            ? HgMenuOption(
                icon: (child.leading! as Icon).icon!,
                label: ((child.title! as Text).data ?? ''),
                selected: selected,
              )
            : child;
    final content = normalizedChild is HgMenuOption
        ? normalizedChild
        : Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
                color: selected ? const Color(0xFF7A1F3D) : null,
                borderRadius: BorderRadius.circular(10)),
            child: DefaultTextStyle.merge(
                style: TextStyle(
                    color:
                        selected ? Colors.white : _HgMenuColors.text(context),
                    fontSize: 13.5),
                child: normalizedChild ?? const SizedBox.shrink()));
    return InkWell(
      onTap: item.enabled
          ? () {
              item.onTap?.call();
              if (item.value != null) {
                onSelected(item.value as T);
              } else {
                onClose();
              }
            }
          : null,
      borderRadius: BorderRadius.circular(10),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) => _escapeFocus(
        focusNode: focusNode,
        onClose: onClose,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: onClose,
              ),
            ),
            Positioned(
              left: menuOffset.dx,
              top: menuOffset.dy,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: width,
                  constraints: BoxConstraints(
                    maxHeight:
                        maxHeight.clamp(1.0, HgMenuMetrics.maxListHeight),
                  ),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _HgMenuColors.surface(context),
                    border: Border.all(color: _HgMenuColors.border(context)),
                    borderRadius:
                        BorderRadius.circular(HgMenuMetrics.outerRadius),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x66000000),
                        blurRadius: 30,
                        offset: Offset(0, 14),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [for (final e in entries) _entry(context, e)],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

class HgSelectField<T> extends StatefulWidget {
  const HgSelectField(
      {required this.items,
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
      this.minWidth = 160,
      this.fieldKey,
      super.key});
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
  final double minWidth;
  final Key? fieldKey;
  @override
  State<HgSelectField<T>> createState() => _HgSelectFieldState<T>();
}

class _HgSelectFieldState<T> extends State<HgSelectField<T>> {
  final _link = LayerLink();
  final _formKey = GlobalKey<FormFieldState<T>>();
  final _focusNode = FocusNode();
  OverlayEntry? _entry;
  ModalRoute<dynamic>? _route;
  T? _selected;
  bool _up = false;
  @override
  void initState() {
    super.initState();
    _selected = widget.value ?? widget.initialValue;
  }

  @override
  void didUpdateWidget(covariant HgSelectField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value ||
        widget.initialValue != oldWidget.initialValue) {
      _selected = widget.value ?? widget.initialValue;
      _formKey.currentState?.didChange(_selected);
    }
  }

  DropdownMenuItem<T>? get _selectedItem {
    for (final item in widget.items) {
      if (item.value == _selected) return item;
    }
    return null;
  }

  void _close() {
    _entry?.remove();
    _entry = null;
    // ignore: deprecated_member_use
    _route?.removeScopedWillPopCallback(_handlePop);
    _route = null;
    if (mounted) setState(() {});
  }

  Future<bool> _handlePop() async {
    if (_entry == null) return true;
    _close();
    return false;
  }

  void _open() {
    if (!widget.enabled || widget.onChanged == null) return;
    if (_entry != null) return _close();
    final render = context.findRenderObject() as RenderBox?;
    if (render == null) return;
    final originGlobal = render.localToGlobal(Offset.zero);
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null || !overlayBox.hasSize) return;
    final origin = overlayBox.globalToLocal(originGlobal);
    final top = origin.dy;
    final bottom = top + render.size.height;
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final overlaySize = overlayBox.size;
    final safeTopLeft = Offset(safe.left + 12, safe.top + 12);
    final safeBottomRight = Offset(
        overlaySize.width - safe.right - 12, screen.height - safe.bottom - 12);
    final viewportLeft = safeTopLeft.dx;
    final viewportRight = safeBottomRight.dx;
    final viewportTop = safeTopLeft.dy;
    final viewportBottom = safeBottomRight.dy;
    final availableViewportWidth =
        (viewportRight - viewportLeft).clamp(0.0, double.infinity).toDouble();
    if (availableViewportWidth <= 0) return;
    final minimumWidth = availableViewportWidth.clamp(0.0, 160.0).toDouble();
    final width = render.size.width
        .clamp(minimumWidth, availableViewportWidth)
        .toDouble();
    final menuLeft =
        origin.dx.clamp(viewportLeft, viewportRight - width).toDouble();
    final preferredTop = bottom + 6;
    final spaceBelow =
        (viewportBottom - preferredTop).clamp(1.0, double.infinity).toDouble();
    final spaceAbove =
        (top - 6 - viewportTop).clamp(1.0, double.infinity).toDouble();
    _up = spaceBelow < HgMenuMetrics.maxListHeight;
    final maxHeight = (_up ? spaceAbove : spaceBelow)
        .clamp(1.0, HgMenuMetrics.maxListHeight)
        .toDouble();
    final preferredMenuTop = _up ? top - 6 - maxHeight : preferredTop;
    final menuTop =
        preferredMenuTop.clamp(viewportTop, viewportBottom - 1).toDouble();
    _entry = OverlayEntry(
        builder: (context) => _SelectOverlay<T>(
            link: _link,
            focusNode: _focusNode,
            up: _up,
            width: width,
            menuOffset: Offset(menuLeft, menuTop),
            maxHeight: maxHeight,
            items: widget.items,
            selected: _selected,
            onSelected: (value) {
              setState(() => _selected = value);
              _formKey.currentState?.didChange(value);
              widget.onChanged?.call(value);
              _close();
            },
            onClose: _close));
    Overlay.of(context, rootOverlay: true).insert(_entry!);
    _route = ModalRoute.of(context);
    // ignore: deprecated_member_use
    _route?.addScopedWillPopCallback(_handlePop);
    _focusNode.requestFocus();
    setState(() {});
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex =
        widget.items.indexWhere((item) => item.value == _selected);
    final selectedBuilders = widget.selectedItemBuilder?.call(context);
    final display = selectedBuilders != null &&
            selectedIndex >= 0 &&
            selectedIndex < selectedBuilders.length
        ? selectedBuilders.elementAt(selectedIndex)
        : (_selectedItem?.child ?? widget.hint);
    return FormField<T>(
      key: _formKey,
      initialValue: _selected,
      validator: widget.validator,
      enabled: widget.enabled,
      builder: (state) => ConstrainedBox(
        constraints: BoxConstraints(minWidth: widget.minWidth, maxWidth: 360),
        child: CompositedTransformTarget(
          link: _link,
          child: InkWell(
            onTap: _open,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: widget.decoration.copyWith(
                errorText: state.errorText,
                enabled: widget.enabled,
              ),
              isEmpty: display == null,
              child: Row(
                children: [
                  Expanded(child: display ?? const SizedBox.shrink()),
                  widget.icon ??
                      Icon(
                        _entry == null
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.keyboard_arrow_up_rounded,
                        color: _HgMenuColors.icon(context),
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectOverlay<T> extends StatelessWidget {
  const _SelectOverlay(
      {required this.link,
      required this.focusNode,
      required this.up,
      required this.width,
      required this.menuOffset,
      required this.maxHeight,
      required this.items,
      required this.selected,
      required this.onSelected,
      required this.onClose});
  final LayerLink link;
  final FocusNode focusNode;
  final bool up;
  final double width;
  final Offset menuOffset;
  final double maxHeight;
  final List<DropdownMenuItem<T>> items;
  final T? selected;
  final ValueChanged<T> onSelected;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) => _escapeFocus(
        focusNode: focusNode,
        onClose: onClose,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: onClose,
              ),
            ),
            Positioned(
              left: menuOffset.dx,
              top: menuOffset.dy,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: width,
                  constraints: BoxConstraints(
                    maxHeight:
                        maxHeight.clamp(1.0, HgMenuMetrics.maxListHeight),
                  ),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _HgMenuColors.surface(context),
                    border: Border.all(color: _HgMenuColors.border(context)),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x66000000),
                        blurRadius: 30,
                        offset: Offset(0, 14),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final item in items)
                          InkWell(
                            onTap: item.enabled
                                ? () => onSelected(item.value as T)
                                : null,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 42),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: item.value == selected
                                    ? _HgMenuColors.selected(context)
                                    : null,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: item.child),
                                  if (item.value == selected)
                                    Icon(Icons.check,
                                        size: 18,
                                        color: _HgMenuColors.icon(context)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

Widget _escapeFocus(
        {required FocusNode focusNode,
        required VoidCallback onClose,
        required Widget child}) =>
    Focus(
      focusNode: focusNode,
      autofocus: false,
      onKeyEvent: (node, event) {
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          onClose();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );

class HgSelectButton<T> extends StatelessWidget {
  const HgSelectButton(
      {required this.items,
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
      this.minWidth = 160,
      super.key});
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
  final double minWidth;
  @override
  Widget build(BuildContext context) => HgSelectField<T>(
      items: items,
      value: value,
      onChanged: onChanged,
      isExpanded: isExpanded,
      icon: icon,
      hint: hint,
      selectedItemBuilder: selectedItemBuilder,
      minWidth: minWidth,
      decoration: const InputDecoration(
          border: InputBorder.none, contentPadding: EdgeInsets.zero));
}
