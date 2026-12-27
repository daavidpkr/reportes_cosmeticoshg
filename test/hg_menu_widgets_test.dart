import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/widgets/hg_menu_widgets.dart';

void main() {
  Widget host({String? value = 'one'}) => MaterialApp(
        theme: ThemeData.light(useMaterial3: true),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              child: HgSelectField<String>(
                key: const ValueKey('shared-select'),
                initialValue: value,
                decoration: const InputDecoration(labelText: 'Selector'),
                items: const [
                  DropdownMenuItem(value: 'one', child: Text('Uno')),
                  DropdownMenuItem(value: 'two', child: Text('Dos')),
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );

  testWidgets('HgSelectField opens and shows one check on the selected item',
      (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.byKey(const ValueKey('shared-select')));
    await tester.pumpAndSettle();

    expect(find.text('Uno'), findsAtLeastNWidgets(1));
    expect(find.text('Dos'), findsAtLeastNWidgets(1));
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('HgSelectField uses the shared maximum list height',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HgSelectField<int>(
            initialValue: 0,
            items: [
              for (var i = 0; i < 20; i++)
                DropdownMenuItem(value: i, child: Text('$i')),
            ],
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byType(HgSelectField<int>));
    await tester.pumpAndSettle();

    expect(find.text('0'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
    expect(HgMenuMetrics.maxListHeight, 236);
  });
}
