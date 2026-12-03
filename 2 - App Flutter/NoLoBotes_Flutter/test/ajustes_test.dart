import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nolobotes/models/ajustes.dart';
import 'package:nolobotes/servicios/controlador_ajustes.dart';
import 'package:nolobotes/servicios/preferencias_ajustes.dart';

import 'servidor_simulado.dart';

/// Baja por la lista de Ajustes hasta ver lo que se busca: una ListView no
/// construye lo que está debajo del pliegue, así que primero hay que llegar.
Future<void> verEnAjustes(WidgetTester tester, Finder objetivo) async {
  await tester.dragUntilVisible(
    objetivo,
    find.byKey(const Key('lista-ajustes')),
    const Offset(0, -120),
  );
  // El arrastre para en cuanto asoma: así queda entero dentro de la pantalla.
  await tester.ensureVisible(objetivo);
  await tester.pumpAndSettle();
}

void main() {
  group('Controlador de ajustes', () {
    test('Lee lo guardado y recuerda cada cambio', () async {
      final almacen = AlmacenAjustesMemoria(
        const Ajustes(temaOscuro: true, orden: OrdenInventario.nombre),
      );
      final controlador = ControladorAjustes(almacen: almacen);

      expect(controlador.cargado, isFalse);
      expect(controlador.ajustes.temaOscuro, isFalse);

      await controlador.cargar();
      expect(controlador.cargado, isTrue);
      expect(controlador.ajustes.temaOscuro, isTrue);
      expect(controlador.ajustes.orden, OrdenInventario.nombre);

      await controlador.cambiarTema(false);
      expect(almacen.valor.temaOscuro, isFalse);
      // El orden no se toca al cambiar el tema.
      expect(almacen.valor.orden, OrdenInventario.nombre);
    });

    test('Avisa a la interfaz solo cuando algo cambia', () async {
      final controlador = ControladorAjustes(
        almacen: AlmacenAjustesMemoria(),
      );
      var avisos = 0;
      controlador.addListener(() => avisos++);

      await controlador.cargar();
      expect(avisos, 1);

      await controlador.cambiarTema(true);
      expect(avisos, 2);

      // Fijar el mismo valor no reconstruye la app.
      await controlador.cambiarTema(true);
      expect(avisos, 2);
    });

    test('Un almacén roto no impide usar la app', () async {
      final controlador = ControladorAjustes(almacen: _AlmacenRoto());
      await controlador.cargar();
      expect(controlador.cargado, isTrue);
      expect(controlador.ajustes, const Ajustes());

      // El cambio vale para esta sesión aunque no se pueda guardar.
      await controlador.cambiarTema(true);
      expect(controlador.ajustes.temaOscuro, isTrue);
    });

    test('El orden guardado se lee por su clave, no por su posición', () {
      expect(
        OrdenInventario.desdeClave('nombre'),
        OrdenInventario.nombre,
      );
      // Una clave desconocida o ausente cae en la regla RN-05.
      expect(OrdenInventario.desdeClave(null), OrdenInventario.vencimiento);
      expect(OrdenInventario.desdeClave('otra'), OrdenInventario.vencimiento);
    });
  });

  group('Pantalla de ajustes', () {
    testWidgets('Muestra la cuenta de la familia y el perfil activo', (
      tester,
    ) async {
      final servidor = ServidorSimulado();
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();

      await irAPestana(tester, 'Ajustes');

      expect(find.text('Familia Demo'), findsOneWidget);
      expect(find.textContaining('estás como Ana'), findsOneWidget);
      expect(find.text('Cambiar de perfil'), findsOneWidget);
    });

    testWidgets('El tema oscuro cambia los colores de toda la app', (
      tester,
    ) async {
      final servidor = ServidorSimulado();
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Ajustes');

      // Se mira el brillo en la barra de abajo, que no se va con el desplazamiento.
      Brightness brillo() => Theme.of(
        tester.element(find.byType(NavigationBar)),
      ).colorScheme.brightness;
      expect(brillo(), Brightness.light);

      await verEnAjustes(tester, find.text('Tema oscuro'));
      await tester.tap(find.widgetWithText(SwitchListTile, 'Tema oscuro'));
      await tester.pumpAndSettle();

      expect(brillo(), Brightness.dark);
      expect(servidor.ajustes.ajustes.temaOscuro, isTrue);
    });

    testWidgets('El orden elegido reordena el inventario', (tester) async {
      final servidor = ServidorSimulado()
        ..alimentos.addAll([
          ServidorSimulado.alimento('a1', 'Zanahoria', '2026-11-10'),
          ServidorSimulado.alimento('a2', 'Atún', '2026-12-20'),
        ]);
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();

      // Por defecto manda el vencimiento: la zanahoria vence antes.
      expect(
        tester.getTopLeft(find.text('Zanahoria')).dy,
        lessThan(tester.getTopLeft(find.text('Atún')).dy),
      );

      await irAPestana(tester, 'Ajustes');
      await verEnAjustes(tester, find.text('Nombre'));
      await tester.tap(find.text('Nombre'));
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Inventario');

      expect(
        tester.getTopLeft(find.text('Atún')).dy,
        lessThan(tester.getTopLeft(find.text('Zanahoria')).dy),
      );
    });

    testWidgets('Prueba el servicio de recetas y muestra la respuesta', (
      tester,
    ) async {
      final servidor = ServidorSimulado();
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Ajustes');

      await verEnAjustes(tester, find.text('Probar conexión'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Probar conexión'));
      await tester.pumpAndSettle();

      expect(servidor.servicioRecetas.consultas, ['filter.php?i=chicken']);
      expect(find.textContaining('GET /filter.php?i=chicken'), findsOneWidget);
      expect(find.textContaining('200 OK · 2 recetas'), findsOneWidget);
    });

    testWidgets('Prueba el servidor NoLoBotes y muestra su estado', (
      tester,
    ) async {
      final servidor = ServidorSimulado();
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Ajustes');

      await verEnAjustes(tester, find.text('Probar estado'));
      await tester.tap(find.text('Probar estado'));
      await tester.pumpAndSettle();

      expect(find.textContaining('GET /api/estado'), findsOneWidget);
      expect(find.textContaining('Código: 200'), findsOneWidget);
    });

    testWidgets('Cerrar sesión pide confirmar antes de salir', (tester) async {
      final servidor = ServidorSimulado();
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Ajustes');

      await tester.tap(find.text('Cerrar sesión').first);
      await tester.pumpAndSettle();
      expect(find.text('¿Cerrar sesión?'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Familia Demo'), findsOneWidget);

      await tester.tap(find.text('Cerrar sesión').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(
        find.text('Inicia sesión con la cuenta de tu familia'),
        findsOneWidget,
      );
    });
  });
}

/// Almacén que falla al leer y al guardar, como un disco lleno.
class _AlmacenRoto implements AlmacenAjustes {
  @override
  Future<Ajustes> leer() async => throw Exception('disco lleno');

  @override
  Future<void> guardar(Ajustes ajustes) async => throw Exception('disco lleno');
}
