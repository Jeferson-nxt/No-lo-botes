import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'servidor_simulado.dart';

Future<void> escribir(WidgetTester tester, String campo, String valor) =>
    tester.enterText(find.widgetWithText(TextFormField, campo), valor);

Future<void> ingresar(WidgetTester tester, {String clave = 'Demo1234'}) async {
  await escribir(tester, 'Correo', 'demo@nolobotes.test');
  await escribir(tester, 'Contraseña', clave);
  await tester.tap(find.text('Iniciar sesión'));
  await tester.pumpAndSettle();
}

Future<void> abrirMenuCuenta(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Cuenta (Ana)'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Sin sesión pide ingresar y valida antes de enviar', (
    tester,
  ) async {
    final servidor = ServidorSimulado();
    await tester.pumpWidget(servidor.app(sinSesion: true));
    await tester.pumpAndSettle();
    expect(
      find.text('Inicia sesión con la cuenta de tu familia'),
      findsOneWidget,
    );
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el correo de la familia.'), findsOneWidget);
    expect(servidor.solicitudes, isNot(contains('POST /api/auth/ingreso')));
  });

  testWidgets('Contraseña incorrecta muestra el error y no entra', (
    tester,
  ) async {
    final servidor = ServidorSimulado();
    await tester.pumpWidget(servidor.app(sinSesion: true));
    await tester.pumpAndSettle();
    await ingresar(tester, clave: 'Equivocada1');
    expect(find.text('Correo o contraseña incorrectos (401).'), findsOneWidget);
    expect(servidor.almacen.datos, isNull);
  });

  testWidgets('Ingresar, elegir perfil y registrar deja el autor', (
    tester,
  ) async {
    final servidor = ServidorSimulado();
    await tester.pumpWidget(servidor.app(sinSesion: true));
    await tester.pumpAndSettle();
    await ingresar(tester);
    expect(find.text('¿Quién eres?'), findsOneWidget);

    await tester.tap(find.text('Luis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    await escribir(tester, 'Nombre', 'Leche');
    await escribir(tester, 'Cantidad', '2');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(servidor.alimentos.single['perfilId'], 'p2');
    expect(find.textContaining('Registró Luis'), findsOneWidget);
  });

  testWidgets('Crear cuenta entra directo al selector con el primer perfil', (
    tester,
  ) async {
    final servidor = ServidorSimulado();
    await tester.pumpWidget(servidor.app(sinSesion: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear una cuenta nueva'));
    await tester.pumpAndSettle();
    await escribir(tester, 'Nombre de la familia', 'Familia Ríos');
    await escribir(tester, 'Correo', 'rios@nolobotes.test');
    await escribir(tester, 'Contraseña', 'ClaveSegura1');
    await escribir(tester, 'Tu nombre', 'Rosa');
    await tester.tap(find.widgetWithText(FilledButton, 'Crear cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Familia Ríos'), findsOneWidget);
    expect(find.text('Rosa'), findsOneWidget);
  });

  testWidgets('Agregar integrante lo suma al selector', (tester) async {
    final servidor = ServidorSimulado();
    servidor.almacen.datos = ServidorSimulado.sesionGuardada(perfil: null);
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar integrante'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Tito');
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.text('Tito'), findsOneWidget);
    expect(servidor.perfiles.map((p) => p['nombre']), contains('Tito'));
  });

  testWidgets('La sesión guardada abre directamente el inventario', (
    tester,
  ) async {
    final servidor = ServidorSimulado()
      ..alimentos.add(
        ServidorSimulado.alimento(
          'a1',
          'Tomate',
          '2026-12-20',
          registradoPor: 'Ana',
        ),
      );
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    expect(find.text('Tomate'), findsOneWidget);
    expect(find.textContaining('Registró Ana'), findsOneWidget);
    expect(servidor.solicitudes, contains('GET /api/auth/sesion'));
  });

  testWidgets('Un token rechazado vuelve al ingreso y borra la sesión', (
    tester,
  ) async {
    final servidor = ServidorSimulado()..tokenVencido = true;
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    expect(
      find.text('Inicia sesión con la cuenta de tu familia'),
      findsOneWidget,
    );
    expect(servidor.almacen.datos, isNull);
  });

  testWidgets('Si el token vence dentro de otra pantalla, regresa al ingreso', (
    tester,
  ) async {
    final servidor = ServidorSimulado();
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    // Una pantalla abierta encima del inventario: al vencer el token no debe
    // quedar ninguna por delante del ingreso.
    await tester.tap(find.byTooltip('Avisos de vencimiento'));
    await tester.pump();
    servidor.tokenVencido = true;
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    await escribir(tester, 'Nombre', 'Leche');
    await escribir(tester, 'Cantidad', '2');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Inicia sesión con la cuenta de tu familia'),
      findsOneWidget,
    );
    expect(find.text('Registrar alimento'), findsNothing);
  });

  testWidgets('Cambiar de perfil cambia el autor del siguiente retiro', (
    tester,
  ) async {
    final servidor = ServidorSimulado()
      ..alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-20'));
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    await abrirMenuCuenta(tester);
    await tester.tap(find.text('Cambiar de perfil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Luis'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usado en receta'));
    await tester.tap(find.text('Confirmar retiro'));
    await tester.pumpAndSettle();
    expect(servidor.movimientos.single['perfilId'], 'p2');
    expect(servidor.almacen.datos!['perfilActivoId'], 'p2');
  });

  testWidgets('Impacto muestra quién retiró cada alimento', (tester) async {
    final servidor = ServidorSimulado()
      ..movimientos.add({
        'id': 'm1',
        'alimentoId': 'a1',
        'nombreAlimento': 'Arroz',
        'cantidad': 1,
        'unidad': 'kg',
        'destino': 'USADO',
        'fecha': '2026-11-10T15:00:00.000Z',
        'perfil': 'Sofía',
      });
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Impacto'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Arroz'), 200);
    expect(find.text('Actividad de la familia'), findsOneWidget);
    expect(find.textContaining('Sofía'), findsOneWidget);
  });

  testWidgets('Cerrar sesión pide confirmar y vuelve al ingreso', (
    tester,
  ) async {
    final servidor = ServidorSimulado()
      ..alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-20'));
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    await abrirMenuCuenta(tester);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(servidor.solicitudes, contains('POST /api/auth/salir'));
    expect(servidor.almacen.datos, isNull);
    expect(find.text('Pan'), findsNothing);
    expect(
      find.text('Inicia sesión con la cuenta de tu familia'),
      findsOneWidget,
    );
  });
}
