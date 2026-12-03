import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nolobotes/app/rutas_app.dart';
import 'package:nolobotes/widgets/inicio_app.dart';

import 'servidor_simulado.dart';

void main() {
  testWidgets('Muestra carga mientras se consulta el servidor', (tester) async {
    final inicio = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: InicioApp(
          inicializar: () => inicio.future,
          child: const Text('Inventario'),
        ),
      ),
    );
    expect(find.text('Conectando con el servidor NoLoBotes…'), findsOneWidget);
    inicio.complete();
    await tester.pump();
    expect(find.text('Inventario'), findsOneWidget);
  });

  testWidgets(
    'Sin sesión y servidor apagado: muestra el error y se recupera al reintentar',
    (tester) async {
      // Para ingresar hace falta el servidor: aquí sí se detiene en el error.
      final servidor = ServidorSimulado()..apagado = true;
      await tester.pumpWidget(servidor.app(sinSesion: true));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo abrir NoLoBotes'), findsOneWidget);
      expect(find.textContaining('No se pudo conectar'), findsOneWidget);

      servidor.apagado = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Inicia sesión con la cuenta de tu familia'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Con sesión y servidor apagado: se usa lo del teléfono y se sube al volver',
    (tester) async {
      final servidor = ServidorSimulado()..apagado = true;
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();
      expect(find.text('No se pudo abrir NoLoBotes'), findsNothing);
      expect(find.text('Sin conexión con el servidor'), findsOneWidget);

      // Registrar sin conexión: queda en el teléfono, marcado «por subir».
      await tester.tap(find.text('Registrar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre'),
        'Leche',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Cantidad'),
        '2',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '«Leche» se guardó en el teléfono. Se subirá al servidor cuando '
          'vuelva la conexión.',
        ),
        findsOneWidget,
      );
      expect(find.text('Leche'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget);
      expect(find.textContaining('1 cambio por subir'), findsOneWidget);
      expect(servidor.alimentos, isEmpty);

      // Vuelve el servidor: Reintentar sube el alta con el mismo id.
      servidor.apagado = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(servidor.alimentos.single['nombre'], 'Leche');
      expect(servidor.alimentos.single['registradoPor'], 'Ana');
      expect(find.text('Sin conexión con el servidor'), findsNothing);
      expect(find.byIcon(Icons.cloud_upload_outlined), findsNothing);
      expect(find.text('Leche'), findsOneWidget);
    },
  );

  testWidgets('Inventario: StreamBuilder ordena por vencimiento y filtra', (
    tester,
  ) async {
    final servidor = ServidorSimulado()
      ..alimentos.addAll([
        ServidorSimulado.alimento('a1', 'Yogur', '2026-12-20', categoriaId: 3),
        ServidorSimulado.alimento('a2', 'Tomate', '2026-11-10', categoriaId: 2),
      ]);
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    final yTomate = tester.getTopLeft(find.text('Tomate')).dy;
    final yYogur = tester.getTopLeft(find.text('Yogur')).dy;
    expect(yTomate, lessThan(yYogur));

    await tester.tap(find.widgetWithText(FilterChip, 'Lácteos'));
    await tester.pumpAndSettle();
    expect(find.text('Tomate'), findsNothing);
    expect(find.text('Yogur'), findsOneWidget);
  });

  testWidgets('Formulario: valida antes de enviar y registra con POST', (
    tester,
  ) async {
    final servidor = ServidorSimulado();
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar alimento'), findsOneWidget);

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el nombre del alimento.'), findsOneWidget);
    expect(
      find.text('La cantidad debe ser un número mayor que cero.'),
      findsOneWidget,
    );
    expect(servidor.solicitudes, isNot(contains('POST /api/alimentos')));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre'),
      'Leche',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Cantidad'),
      '1,5',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(servidor.solicitudes, contains('POST /api/alimentos'));
    expect(find.text('Leche'), findsOneWidget);
    expect(find.text('«Leche» se registró en el servidor.'), findsOneWidget);
    expect(servidor.alimentos.single['cantidad'], 1.5);
  });

  testWidgets('Retiro total: PUT inactivo y POST del movimiento', (
    tester,
  ) async {
    final servidor = ServidorSimulado()
      ..alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-11-20'));
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Regalado / donado'));
    await tester.tap(find.text('Confirmar retiro'));
    await tester.pumpAndSettle();

    expect(
      servidor.solicitudes,
      containsAll(['PUT /api/alimentos/a1', 'POST /api/movimientos']),
    );
    expect(servidor.alimentos.single['activo'], isFalse);
    expect(servidor.movimientos.single['destino'], 'REGALADO');
    expect(
      find.text('Tu inventario está vacío.\nToca Registrar para empezar.'),
      findsOneWidget,
    );
  });

  testWidgets('Ruta con argumento incorrecto muestra un aviso', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: (_) => RutasApp.generar(
          const RouteSettings(name: RutasApp.retiro, arguments: 'incorrecto'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pantalla no disponible'), findsOneWidget);
  });
}
