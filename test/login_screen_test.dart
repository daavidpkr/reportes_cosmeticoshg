import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cosmeticos_hg_reportes/screens/login_screen.dart';

void main() {
  Future<void> pumpLogin(
    WidgetTester tester, {
    required Size size,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();
  }

  testWidgets('desktop keeps both authorized panels visible', (tester) async {
    await pumpLogin(tester, size: const Size(1280, 720));

    final brand = tester.getTopLeft(find.text('COSMÉTICOS HG'));
    final email = tester.getTopLeft(find.byKey(const Key('campoUsuario')));
    final password =
        tester.getTopLeft(find.byKey(const Key('campoContrasena')));
    final button =
        tester.getTopLeft(find.byKey(const Key('botonIniciarSesion')));

    expect(brand.dx, lessThan(640));
    expect(email.dx, greaterThan(640));
    expect(password.dx, greaterThan(640));
    expect(button.dx, greaterThan(640));
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile keeps the form accessible below the brand panel',
      (tester) async {
    await pumpLogin(tester, size: const Size(390, 844));

    expect(find.byKey(const Key('campoUsuario')), findsOneWidget);
    expect(find.byKey(const Key('campoContrasena')), findsOneWidget);
    expect(find.byKey(const Key('botonIniciarSesion')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('botonIniciarSesion')));
    expect(
        tester.getBottomRight(find.byKey(const Key('botonIniciarSesion'))).dx,
        lessThanOrEqualTo(390));
    expect(tester.takeException(), isNull);
  });

  testWidgets('password visibility can be toggled', (tester) async {
    await pumpLogin(tester, size: const Size(1280, 720));
    final password = find.byKey(const Key('campoContrasena'));

    expect(
        tester
            .widget<EditableText>(find.descendant(
              of: password,
              matching: find.byType(EditableText),
            ))
            .obscureText,
        isTrue);
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(
        tester
            .widget<EditableText>(find.descendant(
              of: password,
              matching: find.byType(EditableText),
            ))
            .obscureText,
        isFalse);
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
  });

  testWidgets('validates both required credentials', (tester) async {
    await pumpLogin(tester, size: const Size(1280, 720));

    await tester.tap(find.byKey(const Key('botonIniciarSesion')));
    await tester.pump();

    expect(find.text('Ingresa tu correo electrónico.'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña.'), findsOneWidget);
  });
}
