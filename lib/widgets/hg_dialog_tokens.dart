import 'package:flutter/material.dart';

/// Tokens locales de las ventanas aprobadas de cobros. No modifica el tema global.
class HgDialogTokens {
  const HgDialogTokens._();

  static Color panel(BuildContext context) => context.hgDialogDark
      ? const Color(0xFF251C26)
      : Theme.of(context).colorScheme.surface;

  static Color input(BuildContext context) => context.hgDialogDark
      ? const Color(0xFF2D232E)
      : Theme.of(context).colorScheme.surfaceContainerHighest;

  static Color border(BuildContext context) => context.hgDialogDark
      ? const Color(0xFF493A49)
      : Theme.of(context).colorScheme.outlineVariant;

  static Color muted(BuildContext context) => context.hgDialogDark
      ? const Color(0xFFBBAFBA)
      : Theme.of(context).colorScheme.onSurfaceVariant;

  static Color accent(BuildContext context) =>
      context.hgDialogDark ? const Color(0xFFC9A8D4) : const Color(0xFF7A1F3D);

  static Color burgundy(BuildContext context) =>
      context.hgDialogDark ? const Color(0xFFA84D70) : const Color(0xFF7A1F3D);
}

extension HgDialogBrightness on BuildContext {
  bool get hgDialogDark => Theme.of(this).brightness == Brightness.dark;
}

InputDecoration hgDialogInputDecoration(
  BuildContext context, {
  String? hintText,
  Widget? prefix,
}) =>
    InputDecoration(
      hintText: hintText,
      prefixIcon: prefix,
      filled: true,
      fillColor: HgDialogTokens.input(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: HgDialogTokens.border(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: HgDialogTokens.border(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: HgDialogTokens.accent(context)),
      ),
    );
