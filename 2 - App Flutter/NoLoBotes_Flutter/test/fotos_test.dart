import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'servidor_simulado.dart';

/// Fotos de los alimentos (RF-41) vistas desde la app completa: elegir la foto,
/// subirla al guardar, quitarla, y qué pasa si la subida falla.
void main() {
  /// Pantalla alta, como un teléfono de verdad. La de prueba (600 px) es más
  /// baja que la foto más los campos, y el ListView no construye lo que no
  /// cabe: sin esto los campos del formulario no existirían.
  void pantallaDeTelefono(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  /// Lleva el widget a la vista antes de tocarlo: con la foto arriba, el botón
  /// «Guardar» del formulario queda fuera de la pantalla de prueba.
  Future<void> tocar(WidgetTester tester, Finder objetivo) async {
    await tester.ensureVisible(objetivo);
    await tester.pumpAndSettle();
    await tester.tap(objetivo);
    await tester.pumpAndSettle();
  }

  Future<void> abrirRegistro(WidgetTester tester) async {
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre'),
      'Leche',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Cantidad'), '1');
  }

  testWidgets('Sin cámara ni galería el formulario no ofrece poner foto', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    final servidor = ServidorSimulado();
    // app() usa SelectorNulo por defecto, como un escritorio sin cámara.
    await tester.pumpWidget(servidor.app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    expect(find.text('Tomar foto'), findsNothing);
    expect(find.text('Galería'), findsNothing);
    expect(find.text('Sin foto'), findsNothing);
  });

  testWidgets('Tomar foto y guardar: PUT de los bytes con su tipo', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    final servidor = ServidorSimulado();
    final selector = SelectorFalso();
    await tester.pumpWidget(servidor.app(selectorDeFotos: selector));
    await tester.pumpAndSettle();
    await abrirRegistro(tester);

    expect(find.text('Sin foto'), findsOneWidget);
    await tocar(tester, find.text('Tomar foto'));
    expect(selector.llamadas, ['camara']);
    // Con una foto elegida, el botón pasa a ofrecer cambiarla o quitarla.
    expect(find.text('Cambiar foto'), findsOneWidget);
    expect(find.text('Quitar'), findsOneWidget);
    expect(find.text('Sin foto'), findsNothing);

    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));

    final id = servidor.alimentos.single['id'] as String;
    expect(servidor.solicitudes, contains('PUT /api/alimentos/$id/foto'));
    expect(servidor.fotos[id], SelectorFalso.bytes);
    expect(servidor.tiposDeFoto[id], 'image/jpeg');
    expect(servidor.alimentos.single['tieneFoto'], isTrue);
    expect(find.text('«Leche» se registró en el servidor.'), findsOneWidget);
  });

  testWidgets('La galería manda el tipo que declara la imagen', (tester) async {
    pantallaDeTelefono(tester);
    final servidor = ServidorSimulado();
    final selector = SelectorFalso();
    await tester.pumpWidget(servidor.app(selectorDeFotos: selector));
    await tester.pumpAndSettle();
    await abrirRegistro(tester);

    await tocar(tester, find.text('Galería'));
    expect(selector.llamadas, ['galeria']);
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));

    expect(servidor.tiposDeFoto.values.single, 'image/png');
  });

  testWidgets('Cancelar la cámara deja el alimento sin foto', (tester) async {
    pantallaDeTelefono(tester);
    final servidor = ServidorSimulado();
    final selector = SelectorFalso(cancela: true);
    await tester.pumpWidget(servidor.app(selectorDeFotos: selector));
    await tester.pumpAndSettle();
    await abrirRegistro(tester);

    await tocar(tester, find.text('Tomar foto'));
    expect(selector.llamadas, ['camara']);
    expect(find.text('Tomar foto'), findsOneWidget);
    expect(find.text('Quitar'), findsNothing);

    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));
    expect(servidor.alimentos, hasLength(1));
    expect(servidor.fotos, isEmpty);
    expect(
      servidor.solicitudes.where((s) => s.endsWith('/foto')),
      isEmpty,
    );
  });

  testWidgets('«Quitar» borra la foto guardada con DELETE', (tester) async {
    pantallaDeTelefono(tester);
    final servidor = ServidorSimulado();
    servidor.alimentos.add(servidor.conFoto('a1', 'Pan', '2026-11-20'));
    await tester.pumpWidget(servidor.app(selectorDeFotos: SelectorFalso()));
    await tester.pumpAndSettle();

    await tocar(tester, find.byTooltip('Opciones de Pan'));
    await tocar(tester, find.text('Editar'));
    expect(find.text('Editar alimento'), findsOneWidget);

    await tocar(tester, find.text('Quitar'));
    expect(find.text('Sin foto'), findsOneWidget);
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));

    expect(servidor.solicitudes, contains('DELETE /api/alimentos/a1/foto'));
    expect(servidor.fotos, isEmpty);
    expect(servidor.alimentos.single['tieneFoto'], isFalse);
    expect(find.text('«Pan» se actualizó.'), findsOneWidget);
  });

  testWidgets('Si la foto falla, el alimento queda guardado y se avisa', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    final servidor = ServidorSimulado()..fotoFalla = true;
    await tester.pumpWidget(servidor.app(selectorDeFotos: SelectorFalso()));
    await tester.pumpAndSettle();
    await abrirRegistro(tester);

    await tocar(tester, find.text('Tomar foto'));
    await tocar(tester, find.widgetWithText(FilledButton, 'Guardar'));

    // El alimento sí se registró: no se pierde lo escrito por culpa de la foto.
    expect(servidor.alimentos.single['nombre'], 'Leche');
    expect(servidor.fotos, isEmpty);
    expect(find.text('Leche'), findsOneWidget);
    expect(find.textContaining('La foto no se pudo guardar'), findsOneWidget);
  });

  testWidgets('La lista pide la foto del alimento que la tiene', (
    tester,
  ) async {
    pantallaDeTelefono(tester);
    final servidor = ServidorSimulado();
    servidor.alimentos.addAll([
      servidor.conFoto('a1', 'Pan', '2026-11-20'),
      ServidorSimulado.alimento('a2', 'Queso', '2026-11-25'),
    ]);
    await tester.pumpWidget(servidor.app(selectorDeFotos: SelectorFalso()));
    await tester.pumpAndSettle();

    // Solo una de las dos filas trae imagen; la otra conserva su icono.
    final imagenes = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(imagenes, hasLength(1));
    final direccion = (imagenes.single.image as NetworkImage);
    expect(direccion.url, contains('/api/alimentos/a1/foto'));
    // La versión evita que el teléfono siga mostrando una foto reemplazada.
    expect(direccion.url, contains('?v='));
    expect(direccion.headers?['Authorization'], isNotNull);
  });
}
