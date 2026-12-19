import 'dart:async';

import 'package:cosmeticos_hg_reportes/models/fila_venta.dart';
import 'package:cosmeticos_hg_reportes/screens/general_search_screen.dart';
import 'package:cosmeticos_hg_reportes/screens/invoice_detail_dialog.dart';
import 'package:cosmeticos_hg_reportes/screens/reporte/report_invoice_table.dart';
import 'package:cosmeticos_hg_reportes/services/supabase_reportes_service.dart';
import 'package:cosmeticos_hg_reportes/theme/hg_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

GlobalInvoiceRow invoice({
  String reference = '0002',
  String month = 'Julio 2026',
  int number = 7,
  List<Abono>? payments,
  String seller = '01 - Ana',
  double sale = 100,
  String operationalStatus = 'normal',
}) =>
    GlobalInvoiceRow(
      reportMonth: month,
      row: FilaVenta(
        numero: number,
        referencia: reference,
        cliente: 'Cliente Uno',
        nombreComercial: 'Comercial Uno',
        fecha: '2026-07-15',
        numeroFactura: 'FAC-2',
        vendedor: seller,
        operationalStatus: operationalStatus,
        esmalte: 3,
        venta: sale,
        abonos: payments ?? [Abono(valor: 20), Abono()],
      ),
    );

Widget app({
  required GlobalInvoiceSearch search,
  GlobalPaymentEditor? edit,
  GlobalAdditionalPayments? additional,
  bool mobileCards = false,
  Brightness brightness = Brightness.light,
  GlobalInvoiceDetail? detail,
}) =>
    MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        extensions: [
          brightness == Brightness.dark
              ? HgThemeColors.dark
              : HgThemeColors.light,
        ],
      ),
      home: Scaffold(
        body: GeneralSearchScreen(
          search: search,
          useMobileCards: mobileCards,
          onEditPayment:
              edit ?? (invoice, index, {required isNew}) async => false,
          onManageAdditionalPayments: additional ?? (invoice) async {},
          onOpenDetail: detail,
        ),
      ),
    );

void main() {
  Future<void> runSearch(WidgetTester tester, String value) async {
    await tester.enterText(
      find.byKey(const ValueKey('global-search-field')),
      value,
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  testWidgets('starts empty and clearing cancels and hides results',
      (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(app(
      search: (query, {required offset, required limit}) async {
        calls.add(query);
        return [invoice()];
      },
    ));
    await tester.pump();

    expect(calls, isEmpty);
    expect(find.text('Escribe para buscar una factura'), findsOneWidget);
    expect(find.byType(ReportInvoiceTable), findsNothing);

    await runSearch(tester, '  cliente  ');
    expect(calls, ['cliente']);
    expect(find.byType(ReportInvoiceTable), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('global-search-field')),
      '   ',
    );
    await tester.pump();
    expect(calls, ['cliente']);
    expect(find.text('Escribe para buscar una factura'), findsOneWidget);
    expect(find.byType(ReportInvoiceTable), findsNothing);
  });

  testWidgets('busca términos separados por comas con OR y sin duplicados',
      (tester) async {
    final calls = <String>[];
    final same = invoice();
    await tester.pumpWidget(app(
      search: (query, {required offset, required limit}) async {
        calls.add(query);
        return [same];
      },
    ));
    await runSearch(tester, ' Pepito, , Juan, Farmacia Norte ');
    expect(calls, ['Pepito', 'Juan', 'Farmacia Norte']);
    expect(find.text('Cliente Uno'), findsOneWidget);
  });

  testWidgets('uses the canonical complete report table', (tester) async {
    await tester.pumpWidget(app(
      search: (_, {required offset, required limit}) async => [invoice()],
    ));
    await runSearch(tester, 'cliente');

    expect(find.byType(ReportInvoiceTable), findsOneWidget);
    for (final label
        in ReportInvoiceTable.columnLabels.where((e) => e.isNotEmpty)) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Julio 2026'), findsNothing);
    expect(find.byTooltip('Mes original: Julio 2026'), findsOneWidget);
    expect(find.text('Añadir'), findsOneWidget);
    expect(find.text(r'$20.00'), findsWidgets);
    expect(find.text(r'$80.00'), findsOneWidget);
  });

  testWidgets('la referencia abre el detalle completo y responsive',
      (tester) async {
    late BuildContext searchContext;
    final value = invoice(
      payments: [
        Abono(valor: 20, numeroRecibo: 45, comentario: 'Transferencia'),
        Abono(),
      ],
    );
    await tester.binding.setSurfaceSize(const Size(700, 800));
    await tester.pumpWidget(app(
      search: (_, {required offset, required limit}) async => [value],
      detail: (selected) => showInvoiceDetailDialog(
        searchContext,
        invoice: selected.row,
        reportMonth: selected.reportMonth,
        scheduledDate: DateTime(2026, 8, 17),
        onViewCustomerProfile: () async {
          await showDialog<void>(
            context: searchContext,
            builder: (context) => AlertDialog(
              title: const Text('Perfil del Cliente'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cerrar perfil'),
                ),
              ],
            ),
          );
          return true;
        },
      ),
    ));
    searchContext = tester.element(find.byType(GeneralSearchScreen));
    await runSearch(tester, 'cliente');
    await tester.tap(find.descendant(
      of: find.byTooltip('Mes original: Julio 2026'),
      matching: find.text('2'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Detalle de factura'), findsOneWidget);
    expect(find.text('Factura FAC-2'), findsOneWidget);
    expect(find.text('REF. 2'), findsOneWidget);
    expect(find.text('17/08/2026'), findsNWidgets(2));
    expect(find.textContaining('Recibo 45'), findsOneWidget);
    expect(find.textContaining('Transferencia'), findsOneWidget);
    expect(find.text('Registrar pago completo'), findsOneWidget);
    expect(find.byTooltip('Cerrar'), findsOneWidget);
    await tester.tap(find.text('Ver perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Perfil del Cliente'), findsOneWidget);
    await tester.tap(find.text('Cerrar perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle de factura'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('debounces searches and ignores obsolete responses',
      (tester) async {
    final calls = <String>[];
    final first = Completer<List<GlobalInvoiceRow>>();
    final second = Completer<List<GlobalInvoiceRow>>();
    Future<List<GlobalInvoiceRow>> search(
      String query, {
      required int offset,
      required int limit,
    }) async {
      calls.add(query);
      if (query == 'primera') return first.future;
      if (query == 'segunda') return second.future;
      return [];
    }

    await tester.pumpWidget(app(search: search));
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('global-search-field')), 'primera');
    await tester.pump(const Duration(milliseconds: 349));
    expect(calls, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, ['primera']);

    await tester.enterText(
        find.byKey(const ValueKey('global-search-field')), 'segunda');
    await tester.pump(const Duration(milliseconds: 350));
    second.complete([invoice(reference: '22')]);
    await tester.pump();
    expect(find.text('22'), findsOneWidget);

    first.complete([invoice(reference: '11')]);
    await tester.pump();
    expect(find.text('22'), findsOneWidget);
    expect(find.text('11'), findsNothing);
  });

  testWidgets('pages in groups of 50', (tester) async {
    final offsets = <int>[];
    await tester.pumpWidget(app(
      search: (_, {required offset, required limit}) async {
        offsets.add(offset);
        if (offset == 0) {
          return List.generate(
            50,
            (index) => invoice(reference: '${index + 1}', number: index + 1),
          );
        }
        return [invoice(reference: '51', number: 51)];
      },
    ));
    await runSearch(tester, 'factura');
    expect(offsets, [0]);

    final loadMore = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Cargar más'),
    );
    loadMore.onPressed!();
    await tester.pumpAndSettle();
    expect(offsets, [0, 50]);
    expect(find.text('51'), findsWidgets);
  });

  testWidgets('routes payment and additional actions with monthly context',
      (tester) async {
    final actions = <String>[];
    final value = invoice(
      month: 'Marzo 2025',
      payments: [Abono(), Abono(), Abono(valor: 5)],
    );
    await tester.pumpWidget(app(
      search: (_, {required offset, required limit}) async => [value],
      edit: (item, index, {required isNew}) async {
        actions.add('${item.reportMonth}:$index:$isNew');
        item.row.abonos[index].valor = 25;
        return true;
      },
      additional: (item) async => actions.add('${item.reportMonth}:additional'),
    ));
    await runSearch(tester, 'cliente');

    final firstPayment = tester.widget<OutlinedButton>(find.byKey(
      const ValueKey('global-payment-Marzo 2025-7-0'),
    ));
    firstPayment.onPressed!();
    await tester.pumpAndSettle();
    final additional = tester.widget<IconButton>(find.byKey(
      const ValueKey('global-additional-Marzo 2025-7'),
    ));
    additional.onPressed!();
    await tester.pumpAndSettle();

    expect(actions, ['Marzo 2025:0:false', 'Marzo 2025:additional']);
    expect(find.text(r'$25.00'), findsOneWidget);
  });

  testWidgets('cancelled invoices keep both payment controls disabled',
      (tester) async {
    var attempts = 0;
    await tester.pumpWidget(app(
      search: (_, {required offset, required limit}) async => [
        invoice(operationalStatus: 'cancelled'),
      ],
      edit: (item, index, {required isNew}) async {
        attempts++;
        return true;
      },
    ));
    await runSearch(tester, 'anulada');

    for (var index = 0; index < 2; index++) {
      final button = tester.widget<OutlinedButton>(find.byKey(
        ValueKey('global-payment-Julio 2026-7-$index'),
      ));
      expect(button.onPressed, isNull);
      expect(
          tester.getSize(find.byKey(
            ValueKey('global-payment-Julio 2026-7-$index'),
          )),
          const Size(104, 48));
    }
    expect(attempts, 0);
  });

  testWidgets('paid invoices preserve the existing edit action',
      (tester) async {
    var editedIndex = -1;
    await tester.pumpWidget(app(
      search: (_, {required offset, required limit}) async => [
        invoice(payments: [Abono(valor: 100), Abono()]),
      ],
      edit: (item, index, {required isNew}) async {
        editedIndex = index;
        return false;
      },
    ));
    await runSearch(tester, 'pagada');

    final existing = tester.widget<OutlinedButton>(find.byKey(
      const ValueKey('global-payment-Julio 2026-7-0'),
    ));
    existing.onPressed!();
    await tester.pumpAndSettle();
    expect(editedIndex, 0);
  });

  testWidgets('Android renders responsive cards with all financial actions',
      (tester) async {
    late BuildContext mobileContext;
    await tester.pumpWidget(app(
      mobileCards: true,
      search: (_, {required offset, required limit}) async => [
        invoice(payments: [Abono(valor: 20), Abono(), Abono(valor: 5)]),
      ],
      detail: (selected) => showInvoiceDetailDialog(
        mobileContext,
        invoice: selected.row,
        reportMonth: selected.reportMonth,
        onViewCustomerProfile: () async => false,
      ),
    ));
    await runSearch(tester, 'cliente');
    mobileContext = tester.element(find.byType(GeneralSearchScreen));

    expect(find.byKey(const ValueKey('global-search-cards')), findsOneWidget);
    expect(find.byType(ReportInvoiceTable), findsNothing);
    for (final text in [
      'Cliente Uno',
      'Comercial Uno',
      'FAC-2',
      '01 - Ana',
      r'$100.00',
      r'$25.00',
      r'$75.00',
      'ABONADA',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('global-payment-Julio 2026-7-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('global-additional-Julio 2026-7')),
      findsOneWidget,
    );
    await tester.tap(find.text('Ref. 2'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle de factura'), findsOneWidget);
    expect(find.text('Añadir abono'), findsWidgets);
    expect(find.text('Registrar pago completo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('view-customer-profile')));
    await tester.pumpAndSettle();
    expect(
      find.text('No se pudo identificar al cliente de esta factura.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
        'partial-payment cards use warning colors in ${brightness.name}',
        (tester) async {
      await tester.pumpWidget(app(
        brightness: brightness,
        mobileCards: true,
        search: (_, {required offset, required limit}) async => [invoice()],
      ));
      await runSearch(tester, 'pendiente');

      final card = tester.widget<Card>(find.byKey(
        const ValueKey('global-card-Julio 2026-7-0002'),
      ));
      final warning = brightness == Brightness.dark
          ? HgThemeColors.dark.warning
          : HgThemeColors.light.warning;
      expect(
          card.color,
          warning.withValues(
            alpha: brightness == Brightness.dark ? .28 : .24,
          ));
      final shape = card.shape! as RoundedRectangleBorder;
      expect(
        shape.side.color,
        brightness == Brightness.dark
            ? const Color(0xFFFFFF00)
            : const Color(0xFFFFC400),
      );
      expect(shape.side.width, 1.4);
      expect(tester.takeException(), isNull);
    });
  }
}
