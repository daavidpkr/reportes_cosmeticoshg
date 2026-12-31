import 'dart:math' as math;

import 'package:cosmeticos_hg_reportes/screens/reporte/report_mobile_invoice_card.dart';
import 'package:cosmeticos_hg_reportes/theme/hg_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _luminance(Color color) {
  double channel(double value) {
    return value <= .03928
        ? value / 12.92
        : math.pow((value + .055) / 1.055, 2.4).toDouble();
  }

  return .2126 * channel(color.r) +
      .7152 * channel(color.g) +
      .0722 * channel(color.b);
}

double _contrast(Color foreground, Color background) {
  final first = _luminance(foreground);
  final second = _luminance(background);
  final lighter = math.max(first, second);
  final darker = math.min(first, second);
  return (lighter + .05) / (darker + .05);
}

ReportMobileInvoiceCardData _data(String state) => ReportMobileInvoiceCardData(
      number: 1,
      customerName: 'Cliente ficticio',
      reference: '001',
      invoiceNumber: 'F-001',
      balance: 100,
      sale: 120,
      cancelled: state == 'Anulada',
      paid: state == 'Pagada',
      partialPayment: state == 'Abono',
      statusLabel: state == 'Vencida' ? 'Vencida' : null,
      sellerDisplay: '01 - Ana',
      nailPolish: '2',
    );

Widget _cardTheme(HgThemeColors colors, List<String> states) => MaterialApp(
      theme: ThemeData(
        brightness:
            colors == HgThemeColors.dark ? Brightness.dark : Brightness.light,
        extensions: [colors],
      ),
      home: Scaffold(
        backgroundColor: colors == HgThemeColors.dark
            ? const Color(0xFF171217)
            : const Color(0xFFF5F3F6),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              for (final state in states) ...[
                ReportMobileInvoiceCard(data: _data(state)),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );

void main() {
  const states = ['Pagada', 'Pendiente', 'Abono', 'Vencida', 'Anulada'];

  for (final colors in [HgThemeColors.light, HgThemeColors.dark]) {
    testWidgets(
        'tarjetas reales ${colors == HgThemeColors.light ? 'claras' : 'oscuras'} separan colores y cumplen WCAG',
        (tester) async {
      await tester.pumpWidget(_cardTheme(colors, states));

      for (final state in states) {
        final pill = tester.widget<Container>(
            find.byKey(Key('invoice-status-pill-${state.toLowerCase()}')));
        final decoration = pill.decoration! as BoxDecoration;
        final background = decoration.color!;
        final border = decoration.border!.top.color;
        final text = tester.widget<Text>(find.descendant(
            of: find.byKey(Key('invoice-status-pill-${state.toLowerCase()}')),
            matching: find.byType(Text)));
        final foreground = text.style!.color!;

        expect(background, isNot(border));
        expect(foreground, isNot(background));
        expect(_contrast(foreground, background), greaterThanOrEqualTo(4.5));
        expect(border.a, greaterThan(0));
      }
    });
  }

  testWidgets('golden de tarjetas financieras reales en tema claro',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 650));
    await tester.pumpWidget(_cardTheme(HgThemeColors.light, states));
    await expectLater(find.byType(Scaffold),
        matchesGoldenFile('goldens/report_mobile_invoice_cards_light.png'));
  });

  testWidgets('golden de tarjetas financieras reales en tema oscuro',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 650));
    await tester.pumpWidget(_cardTheme(HgThemeColors.dark, states));
    await expectLater(find.byType(Scaffold),
        matchesGoldenFile('goldens/report_mobile_invoice_cards_dark.png'));
  });
}
