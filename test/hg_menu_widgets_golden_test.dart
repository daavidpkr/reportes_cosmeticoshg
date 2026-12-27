import 'package:cosmeticos_hg_reportes/widgets/hg_menu_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _fixture(Brightness brightness) => MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7A1F3D),
          brightness: brightness,
        ),
      ),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HgActionMenuButton<String>(
                  key: const Key('golden-action'),
                  child: const Text('Acciones'),
                  itemBuilder: (_) => [
                    const HgMenuHeader<String>('Cosméticos HG'),
                    HgMenuItem<String>(
                      value: 'one',
                      icon: Icons.people_outline,
                      label: 'Vendedores',
                      checked: true,
                    ),
                    HgMenuItem<String>(
                      value: 'two',
                      icon: Icons.insights_outlined,
                      label: 'Estadísticas',
                    ),
                    const PopupMenuDivider(height: 10),
                    HgMenuItem<String>(
                      value: 'delete',
                      icon: Icons.delete_outline,
                      label: 'Eliminar',
                      compact: true,
                      destructive: true,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                HgSelectField<String>(
                  key: const Key('golden-select'),
                  initialValue: 'one',
                  decoration: const InputDecoration(labelText: 'Vendedor'),
                  items: const [
                    DropdownMenuItem(value: 'one', child: Text('Vendedores')),
                    DropdownMenuItem(value: 'two', child: Text('Estadísticas')),
                    DropdownMenuItem(
                        value: 'three',
                        child: Text('Un nombre largo de vendedor')),
                  ],
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('menú personalizado ${brightness.name}', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(_fixture(brightness));
      await tester.tap(find.byKey(const Key('golden-action')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hg_action_menu_${brightness.name}.png'),
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('golden-select')));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/hg_select_menu_${brightness.name}.png'),
      );
      await tester.binding.setSurfaceSize(null);
    });
  }
}
