import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/widgets/hg_month_year_selector.dart';

void main() {
  testWidgets(
      'ordena años y meses de forma descendente y cambia jerárquicamente',
      (tester) async {
    int? year = 2025;
    int? month = 12;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: HgMonthYearSelector(
            years: const [2024, 2026, 2025],
            monthsByYear: const {
              2025: [1, 12, 6],
              2026: [2]
            },
            selectedYear: year,
            selectedMonth: month,
            onChanged: (newYear, newMonth) => setState(() {
              year = newYear;
              month = newMonth;
            }),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Diciembre 2025'));
    await tester.pumpAndSettle();
    expect(find.text('Elige el año'), findsOneWidget);
    await tester.tap(find.text('2026'));
    await tester.pumpAndSettle();
    expect(find.text('Febrero'), findsOneWidget);
    expect(find.text('Junio'), findsNothing);
    await tester.tap(find.text('Febrero'));
    await tester.pumpAndSettle();
    expect(year, 2026);
    expect(month, 2);
    expect(find.text('Febrero 2026'), findsOneWidget);
  });
}
