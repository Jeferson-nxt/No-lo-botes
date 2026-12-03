import 'package:flutter/material.dart';

import '../repositories/inventario.dart';
import '../repositories/recetas.dart';
import '../servicios/controlador_ajustes.dart';
import '../servicios/controlador_avisos.dart';
import '../servicios/controlador_sesion.dart';
import '../servicios/fotos.dart';
import '../widgets/proveedor_ajustes.dart';
import '../widgets/proveedor_avisos.dart';
import '../widgets/proveedor_fotos.dart';
import '../widgets/proveedor_inventario.dart';
import '../widgets/proveedor_recetas.dart';
import '../widgets/proveedor_sesion.dart';
import 'rutas_app.dart';

/// Widget raíz: entrega el repositorio y la sesión a todo el árbol y configura MaterialApp.
class NoLoBotesApp extends StatelessWidget {
  final RepositorioInventario repositorio;
  final ControladorSesion sesion;
  final ControladorAvisos avisos;

  /// Recetas de TheMealDB (pantalla Recetas y la prueba de Ajustes).
  final RepositorioRecetas recetas;

  /// Tema y orden del inventario, guardados en el teléfono.
  final ControladorAjustes ajustes;

  /// De dónde salen las fotos de los alimentos. Sin cámara ni galería la app
  /// funciona igual: solo deja de ofrecer la foto.
  final SelectorDeFotos selectorDeFotos;

  const NoLoBotesApp({
    super.key,
    required this.repositorio,
    required this.sesion,
    required this.avisos,
    required this.recetas,
    required this.ajustes,
    this.selectorDeFotos = const SelectorNulo(),
  });

  /// Verde de la paleta Material 3 de la app Kotlin (Theme.kt).
  static const verde = Color(0xFF1B6B4A);

  @override
  Widget build(BuildContext context) {
    return ProveedorSesion(
      controlador: sesion,
      child: ProveedorAvisos(
        controlador: avisos,
        child: ProveedorAjustes(
          controlador: ajustes,
          child: ProveedorInventario(
            repositorio: repositorio,
            child: ProveedorRecetas(
              repositorio: recetas,
              child: ProveedorFotos(
                selector: selectorDeFotos,
                child: const _App(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static ThemeData tema(Brightness brillo) => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: verde, brightness: brillo),
    useMaterial3: true,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
  );
}

/// La MaterialApp aparte, por debajo de los proveedores: así el interruptor de
/// tema oscuro de Ajustes la reconstruye sin tocar el resto del árbol.
class _App extends StatelessWidget {
  const _App();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NoLoBotes',
    debugShowCheckedModeBanner: false,
    theme: NoLoBotesApp.tema(Brightness.light),
    darkTheme: NoLoBotesApp.tema(Brightness.dark),
    // Mientras no se lean los ajustes guardados se respeta el tema del
    // teléfono; después manda lo que eligió la familia.
    themeMode: switch (ProveedorAjustes.de(context)) {
      final controlador when !controlador.cargado => ThemeMode.system,
      final controlador when controlador.ajustes.temaOscuro => ThemeMode.dark,
      _ => ThemeMode.light,
    },
    initialRoute: RutasApp.inicio,
    onGenerateRoute: RutasApp.generar,
  );
}
