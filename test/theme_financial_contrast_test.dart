import 'dart:math' as math;

import 'package:cosmeticos_hg_reportes/theme/hg_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _luminance(Color color) {
  double channel(int value) {
    final s = value / 255;
    return s <= .03928
        ? s / 12.92
        : math.pow((s + .055) / 1.055, 2.4).toDouble();
  }

  return .2126 * channel((color.r * 255).round()) +
      .7152 * channel((color.g * 255).round()) +
      .0722 * channel((color.b * 255).round());
}

double _contrast(Color foreground, Color background) {
  final a = _luminance(foreground);
  final b = _luminance(background);
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + .05) / (darker + .05);
}

void main() {
  test('cada estado financiero tiene tokens independientes y contraste WCAG',
      () {
    for (final colors in [HgThemeColors.light, HgThemeColors.dark]) {
      final pairs = [
        (colors.paidForeground, colors.paidBackground),
        (colors.pendingForeground, colors.pendingBackground),
        (colors.partialForeground, colors.partialBackground),
        (colors.overdueForeground, colors.overdueBackground),
        (colors.cancelledForeground, colors.cancelledBackground),
      ];
      for (final pair in pairs) {
        expect(pair.$1, isNot(pair.$2));
        expect(_contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
    }
  });
}
