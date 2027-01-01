import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/widgets/payment_editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('nuevo abono usa la fecha actual de Ecuador', (tester) async {
    final today = DateTime(2026, 12, 31);
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (value) {
        context = value;
        return FilledButton(
          onPressed: () => showPaymentEditorDialog(
            context: context,
            title: 'Nuevo abono',
            initialPayment: Abono(valor: 0),
            availableBalance: 10,
            defaultDateToToday: true,
            todayInEcuador: () => today,
          ),
          child: const Text('Abrir'),
        );
      }),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();

    expect(
      find.text('Fecha del abono: ${_format(today)}'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('add-payment-comment')), findsOneWidget);
    expect(find.byKey(const ValueKey('payment-comment')), findsNothing);
  });

  testWidgets('edición muestra la fecha guardada y conserva históricos nulos',
      (tester) async {
    late BuildContext context;
    final savedDate = DateTime(2026, 12, 18);
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (value) {
        context = value;
        return Column(
          children: [
            FilledButton(
              onPressed: () => showPaymentEditorDialog(
                context: context,
                title: 'Editar abono',
                initialPayment: Abono(valor: 5, fecha: savedDate),
                availableBalance: 10,
              ),
              child: const Text('Guardado'),
            ),
            FilledButton(
              onPressed: () => showPaymentEditorDialog(
                context: context,
                title: 'Histórico',
                initialPayment: Abono(valor: 5),
                availableBalance: 10,
              ),
              child: const Text('Histórico'),
            ),
          ],
        );
      }),
    ));

    await tester.tap(find.text('Guardado'));
    await tester.pumpAndSettle();
    expect(find.text('Fecha del abono: 18/12/2026'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Histórico'));
    await tester.pumpAndSettle();
    expect(find.text('Fecha del abono: No disponible'), findsOneWidget);
  });

  test('fecha de Ecuador cambia de día en el límite UTC', () {
    expect(
      fechaEcuadorDesdeUtc(DateTime.utc(2026, 12, 20, 4, 59)),
      DateTime(2026, 12, 19),
    );
    expect(
      fechaEcuadorDesdeUtc(DateTime.utc(2026, 12, 20, 5)),
      DateTime(2026, 12, 20),
    );
    expect(
      fechaEcuadorDesdeUtc(DateTime.utc(2027, 1, 1, 4, 59)),
      DateTime(2026, 12, 31),
    );
    expect(
      fechaEcuadorDesdeUtc(DateTime.utc(2027, 1, 1, 5)),
      DateTime(2027, 1, 1),
    );
    expect(
      fechaEcuadorDesdeUtc(DateTime.utc(2028, 2, 29, 5)),
      DateTime(2028, 2, 29),
    );
  });

  testWidgets('permite cambiar la fecha con el calendario', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (value) {
        context = value;
        return FilledButton(
          onPressed: () => showPaymentEditorDialog(
            context: context,
            title: 'Nuevo abono',
            initialPayment: Abono(),
            availableBalance: 10,
            defaultDateToToday: true,
            todayInEcuador: () => DateTime(2026, 12, 31),
          ),
          child: const Text('Abrir'),
        );
      }),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('payment-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Fecha del abono: 15/12/2026'), findsOneWidget);
  });
}

String _format(DateTime date) => '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/'
    '${date.year.toString().padLeft(4, '0')}';
