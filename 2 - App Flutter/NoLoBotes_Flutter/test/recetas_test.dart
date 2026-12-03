import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nolobotes/models/receta.dart';
import 'package:nolobotes/repositories/recetas.dart';
import 'package:nolobotes/servicios/cache_recetas.dart';
import 'package:nolobotes/servicios/traductor_ingredientes.dart';

import 'recetas_simuladas.dart';
import 'servidor_simulado.dart';

/// Fecha de vencimiento relativa a hoy (aaaa-mm-dd). Los atajos de Recetas omiten lo
/// vencido, así que una fecha fija dejaba de funcionar en cuanto pasaba.
String _enDias(int dias) =>
    DateTime.now().add(Duration(days: dias)).toIso8601String().substring(0, 10);

void main() {
  group('Traducción del ingrediente', () {
    test('Traduce lo que está en la tabla, con tildes y en plural', () {
      expect(terminoParaApi('Pollo').termino, 'chicken');
      expect(terminoParaApi('Tomates').termino, 'tomato');
      expect(terminoParaApi('Limones').termino, 'lime');
      expect(terminoParaApi('Plátano').termino, 'banana');
      expect(terminoParaApi('Champiñones').termino, 'mushrooms');
    });

    test('Prefiere la frase más larga que conoce', () {
      expect(terminoParaApi('pechuga de pollo').termino, 'chicken_breast');
      expect(terminoParaApi('pollo').termino, 'chicken');
      // De una frase que no está, se queda con la palabra que sí conoce.
      expect(terminoParaApi('leche evaporada').termino, 'milk');
      expect(terminoParaApi('jugo de naranja').termino, 'orange');
    });

    test('Lo que no está en la tabla se envía tal cual', () {
      final desconocido = terminoParaApi('Rocoto relleno');
      expect(desconocido.termino, 'rocoto_relleno');
      expect(desconocido.traducido, isFalse);
      expect(terminoParaApi('Pollo').traducido, isTrue);
    });
  });

  group('Repositorio de recetas', () {
    test('Busca en el servicio y guarda el resultado en el teléfono', () async {
      final servicio = ServicioRecetasFalso();
      final almacen = AlmacenRecetasMemoria();
      final repositorio = servicio.repositorio(almacen: almacen);

      final resultado = await repositorio.buscar('Pollo');

      expect(servicio.consultas, ['filter.php?i=chicken']);
      final encontradas = resultado as RecetasEncontradas;
      expect(encontradas.origen, OrigenDato.servicio);
      expect(encontradas.termino, 'chicken');
      expect(encontradas.recetas.map((r) => r.titulo), [
        'Brown Stew Chicken',
        'Chicken Alfredo Primavera',
      ]);
      expect(almacen.busquedas['chicken']?.recetas.length, 2);
    });

    test('Sin resultados devuelve una lista vacía, no un error', () async {
      final repositorio = ServicioRecetasFalso().repositorio();
      // El servicio responde {"meals": null} para un ingrediente que no tiene.
      final resultado = await repositorio.buscar('cordero');
      expect((resultado as RecetasEncontradas).recetas, isEmpty);
    });

    test('Sin conexión muestra la última búsqueda guardada', () async {
      final servicio = ServicioRecetasFalso();
      final almacen = AlmacenRecetasMemoria();
      final repositorio = servicio.repositorio(almacen: almacen);
      await repositorio.buscar('pollo');

      servicio.sinConexion = true;
      final resultado = await repositorio.buscar('pollo');

      final encontradas = resultado as RecetasEncontradas;
      expect(encontradas.origen, OrigenDato.guardado);
      expect(encontradas.recetas.length, 2);
      expect(encontradas.guardadaEn, isNotNull);
    });

    test('Sin conexión y sin nada guardado explica el motivo', () async {
      final servicio = ServicioRecetasFalso()..sinConexion = true;
      final resultado = await servicio.repositorio().buscar('pollo');
      expect(
        (resultado as RecetasFallidas).mensaje,
        'Sin conexión con el servicio de recetas.',
      );
    });

    test('Un error del servicio se traduce a su código', () async {
      final servicio = ServicioRecetasFalso()..codigoDeError = 429;
      final resultado = await servicio.repositorio().buscar('pollo');
      final fallo = resultado as RecetasFallidas;
      expect(fallo.codigo, 429);
      expect(fallo.mensaje, contains('429'));
    });

    test('Pide un ingrediente cuando el campo está vacío', () async {
      final servicio = ServicioRecetasFalso();
      final resultado = await servicio.repositorio().buscar('   ');
      expect((resultado as RecetasFallidas).mensaje, 'Escribe un ingrediente.');
      expect(servicio.consultas, isEmpty);
    });

    test('El detalle junta los 20 campos sueltos de ingrediente', () async {
      final repositorio = ServicioRecetasFalso().repositorio();
      final resultado = await repositorio.detalle('52940');

      final detalle = (resultado as DetalleEncontrado).detalle;
      expect(detalle.titulo, 'Brown Stew Chicken');
      expect(detalle.categoria, 'Chicken');
      expect(detalle.ingredientes.map((i) => i.nombre), ['Chicken', 'Tomato']);
      expect(detalle.ingredientes.first.medida, '1 whole');
      expect(detalle.preparacion, contains('Sazona el pollo'));
    });

    test('Una receta ya guardada se abre sin volver a consultar', () async {
      final servicio = ServicioRecetasFalso();
      final almacen = AlmacenRecetasMemoria();
      final repositorio = servicio.repositorio(almacen: almacen);
      await repositorio.detalle('52940');
      servicio.consultas.clear();

      final resultado = await repositorio.detalle('52940');

      expect(servicio.consultas, isEmpty);
      expect((resultado as DetalleEncontrado).origen, OrigenDato.guardado);
    });

    test('Una receta que el servicio ya no tiene se avisa', () async {
      final repositorio = ServicioRecetasFalso().repositorio();
      final resultado = await repositorio.detalle('99999');
      expect((resultado as DetalleFallido).codigo, 404);
    });

    test('La prueba de Ajustes informa responda o no el servicio', () async {
      final servicio = ServicioRecetasFalso();
      final buena = await servicio.repositorio().probarServicio();
      expect(buena.codigo, 200);
      expect(buena.descripcion, contains('2 recetas'));

      servicio.sinConexion = true;
      final mala = await servicio.repositorio().probarServicio();
      expect(mala.codigo, isNull);
      expect(mala.descripcion, contains('Sin conexión'));
    });
  });

  group('Pantalla de recetas', () {
    testWidgets('Busca por ingrediente y abre el detalle', (tester) async {
      final servidor = ServidorSimulado()
        ..alimentos.add(ServidorSimulado.alimento('a1', 'Pollo', _enDias(9)));
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();

      await irAPestana(tester, 'Recetas');
      expect(find.text('¿Qué cocino con esto?'), findsOneWidget);

      // El atajo con lo que hay en el inventario.
      await tester.tap(find.widgetWithText(ActionChip, 'Pollo'));
      await tester.pumpAndSettle();
      expect(servidor.servicioRecetas.consultas, ['filter.php?i=chicken']);
      expect(find.text('Brown Stew Chicken'), findsOneWidget);
      expect(find.textContaining('2 recetas'), findsOneWidget);

      await tester.tap(find.text('Brown Stew Chicken'));
      await tester.pumpAndSettle();
      // La foto ocupa el alto de la pantalla: hay que bajar para ver la receta.
      await tester.dragUntilVisible(
        find.text('Ingredientes (2)'),
        find.byKey(const Key('lista-receta')),
        const Offset(0, -120),
      );
      expect(find.text('Ingredientes (2)'), findsOneWidget);
      expect(find.text('• Chicken'), findsOneWidget);
      expect(find.text('1 whole'), findsOneWidget);

      await tester.dragUntilVisible(
        find.text('Preparación'),
        find.byKey(const Key('lista-receta')),
        const Offset(0, -120),
      );
      expect(find.textContaining('Sazona el pollo'), findsOneWidget);
    });

    testWidgets('Sin recetas lo dice en vez de quedarse en blanco', (
      tester,
    ) async {
      final servidor = ServidorSimulado();
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Recetas');

      await tester.enterText(find.byType(TextField), 'cordero');
      await tester.tap(find.text('Buscar recetas'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Sin recetas para «cordero»'), findsOneWidget);
    });

    testWidgets('Sin conexión muestra el aviso y deja reintentar', (
      tester,
    ) async {
      final servidor = ServidorSimulado()
        ..servicioRecetas.sinConexion = true
        ..alimentos.add(ServidorSimulado.alimento('a1', 'Pollo', _enDias(9)));
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Recetas');

      await tester.tap(find.widgetWithText(ActionChip, 'Pollo'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sin conexión con el servicio'),
        findsOneWidget,
      );

      servidor.servicioRecetas.sinConexion = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Brown Stew Chicken'), findsOneWidget);
    });

    testWidgets('Desde un alimento se llega a sus recetas', (tester) async {
      final servidor = ServidorSimulado()
        ..alimentos.add(ServidorSimulado.alimento('a1', 'Tomate', _enDias(9)));
      await tester.pumpWidget(servidor.app());
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Opciones de Tomate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buscar recetas'));
      await tester.pumpAndSettle();

      expect(servidor.servicioRecetas.consultas, ['filter.php?i=tomato']);
      expect(find.text('Spaghetti Bolognese'), findsOneWidget);
    });
  });
}
