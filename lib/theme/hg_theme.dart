import 'package:flutter/material.dart';

@immutable
class HgThemeColors extends ThemeExtension<HgThemeColors> {
  const HgThemeColors({
    required this.panel,
    required this.input,
    required this.tableHeader,
    required this.mutedText,
    required this.disabledText,
    required this.burgundy,
    required this.plum,
    required this.lilac,
    required this.gold,
    required this.positive,
    required this.positiveContainer,
    required this.warning,
    required this.warningContainer,
    required this.danger,
    required this.hover,
    required this.paidForeground,
    required this.paidBackground,
    required this.paidBorder,
    required this.pendingForeground,
    required this.pendingBackground,
    required this.pendingBorder,
    required this.partialForeground,
    required this.partialBackground,
    required this.partialBorder,
    required this.overdueForeground,
    required this.overdueBackground,
    required this.overdueBorder,
    required this.cancelledForeground,
    required this.cancelledBackground,
    required this.cancelledBorder,
    required this.infoForeground,
    required this.infoBackground,
    required this.infoBorder,
    required this.financialSurface,
    required this.financialSurfaceVariant,
    required this.financialProgressTrack,
    required this.financialProgressValue,
  });

  final Color panel;
  final Color input;
  final Color tableHeader;
  final Color mutedText;
  final Color disabledText;
  final Color burgundy;
  final Color plum;
  final Color lilac;
  final Color gold;
  final Color positive;
  final Color positiveContainer;
  final Color warning;
  final Color warningContainer;
  final Color danger;
  final Color hover;
  final Color paidForeground, paidBackground, paidBorder;
  final Color pendingForeground, pendingBackground, pendingBorder;
  final Color partialForeground, partialBackground, partialBorder;
  final Color overdueForeground, overdueBackground, overdueBorder;
  final Color cancelledForeground, cancelledBackground, cancelledBorder;
  final Color infoForeground, infoBackground, infoBorder;
  final Color financialSurface, financialSurfaceVariant;
  final Color financialProgressTrack, financialProgressValue;

  static const light = HgThemeColors(
    panel: Colors.white,
    input: Colors.white,
    tableHeader: Color(0xFFF5F3F6),
    mutedText: Color(0xFF665765),
    disabledText: Color(0xFF817681),
    burgundy: Color(0xFF7A1F3D),
    plum: Color(0xFF3D1A4A),
    lilac: Color(0xFFC9A8D4),
    gold: Color(0xFF805D00),
    positive: Color(0xFF28613E),
    positiveContainer: Color(0xFFE5F2E9),
    warning: Color(0xFF865900),
    warningContainer: Color(0xFFFBF0DC),
    danger: Color(0xFF9A2945),
    hover: Color(0x147A1F3D),
    paidForeground: Color(0xFF1B5E36),
    paidBackground: Color(0xFFE5F2E9),
    paidBorder: Color(0xFF28613E),
    pendingForeground: Color(0xFF514650),
    pendingBackground: Color(0xFFF7F4F7),
    pendingBorder: Color(0xFF817681),
    partialForeground: Color(0xFF5D4300),
    partialBackground: Color(0xFFFBF0DC),
    partialBorder: Color(0xFF865900),
    overdueForeground: Color(0xFF075777),
    overdueBackground: Color(0xFFE5F4FF),
    overdueBorder: Color(0xFF126B95),
    cancelledForeground: Color(0xFF7B1832),
    cancelledBackground: Color(0xFFFCE7EC),
    cancelledBorder: Color(0xFF9A2945),
    infoForeground: Color(0xFF4B2760),
    infoBackground: Color(0xFFF2E9F4),
    infoBorder: Color(0xFF7A1F3D),
    financialSurface: Color(0xFFFFF7FA),
    financialSurfaceVariant: Color(0xFFF8EAF1),
    financialProgressTrack: Color(0xFFE8C878),
    financialProgressValue: Color(0xFF28613E),
  );

  static const dark = HgThemeColors(
    panel: Color(0xFF251C26),
    input: Color(0xFF2D232E),
    tableHeader: Color(0xFF211922),
    mutedText: Color(0xFFBBAFBA),
    disabledText: Color(0xFF81747F),
    burgundy: Color(0xFFA84D70),
    plum: Color(0xFFC9A8D4),
    lilac: Color(0xFFC9A8D4),
    gold: Color(0xFFC9A24C),
    positive: Color(0xFF72B88A),
    positiveContainer: Color(0xFF20372A),
    warning: Color(0xFFD4AC5B),
    warningContainer: Color(0xFF3A2D1D),
    danger: Color(0xFFE17A91),
    hover: Color(0x2EA84D70),
    paidForeground: Color(0xFFA8E0BB),
    paidBackground: Color(0xFF20372A),
    paidBorder: Color(0xFF72B88A),
    pendingForeground: Color(0xFFBBAFBA),
    pendingBackground: Color(0xFF251C26),
    pendingBorder: Color(0xFF81747F),
    partialForeground: Color(0xFFFFD98A),
    partialBackground: Color(0xFF3A2D1D),
    partialBorder: Color(0xFFD4AC5B),
    overdueForeground: Color(0xFF8ED8FF),
    overdueBackground: Color(0xFF173142),
    overdueBorder: Color(0xFF00B7FF),
    cancelledForeground: Color(0xFFFFB3C2),
    cancelledBackground: Color(0xFF4B2632),
    cancelledBorder: Color(0xFFE17A91),
    infoForeground: Color(0xFFE2B8F0),
    infoBackground: Color(0xFF3A293E),
    infoBorder: Color(0xFFA84D70),
    financialSurface: Color(0xFF251C26),
    financialSurfaceVariant: Color(0xFF2D232E),
    financialProgressTrack: Color(0xFF6D5527),
    financialProgressValue: Color(0xFF72B88A),
  );

  @override
  HgThemeColors copyWith() => this;

  @override
  HgThemeColors lerp(covariant HgThemeColors? other, double t) =>
      other == null ? this : (t < .5 ? this : other);
}

extension HgThemeContext on BuildContext {
  HgThemeColors get hg {
    final theme = Theme.of(this);
    return theme.extension<HgThemeColors>() ??
        (theme.brightness == Brightness.dark
            ? HgThemeColors.dark
            : HgThemeColors.light);
  }
}
