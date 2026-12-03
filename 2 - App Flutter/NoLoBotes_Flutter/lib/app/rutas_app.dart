import 'package:flutter/material.dart';

import '../models/alimento.dart';
import '../models/receta.dart';
import '../screens/ajustes.dart';
import '../screens/alimento_form.dart';
import '../screens/avisos.dart';
import '../screens/impacto.dart';
import '../screens/recetas.dart';
import '../screens/retiro.dart';
import '../screens/servidor.dart';
import '../widgets/cascara_principal.dart';
import '../widgets/inicio_app.dart';
import '../widgets/puerta_sesion.dart';

/// Rutas con nombre de la aplicación. Cada argumento se valida antes de
/// construir la pantalla, así una ruta mal llamada no produce un cast inválido.
abstract final class RutasApp {
  static const inicio = '/';
  static const alimento = '/alimento';
  static const retiro = '/retiro';
  static const impacto = '/impacto';
  static const servidor = '/servidor';
  static const avisos = '/avisos';
  static const recetas = '/recetas';
  static const receta = '/receta';
  static const ajustes = '/ajustes';

  static Route<dynamic> generar(RouteSettings ruta) {
    final datos = ruta.arguments;
    final Widget pantalla = switch (ruta.name) {
      inicio => const InicioApp(child: PuertaSesion(child: CascaraPrincipal())),
      // Sin argumento se registra; con un Alimento se edita.
      alimento when datos == null || datos is Alimento => AlimentoForm(
        alimento: datos as Alimento?,
      ),
      // Retirar exige saber qué alimento.
      retiro when datos is Alimento => Retiro(alimento: datos),
      impacto => const Impacto(),
      servidor => const PantallaServidor(),
      avisos => const PantallaAvisos(),
      // Sin argumento se abre vacía; con un texto, buscando ese ingrediente.
      recetas when datos == null || datos is String => PantallaRecetas(
        ingrediente: datos as String?,
      ),
      // Abrir una receta exige saber cuál.
      receta when datos is Receta => PantallaDetalleReceta(receta: datos),
      ajustes => const PantallaAjustes(),
      _ => const _RutaInvalida(),
    };
    return MaterialPageRoute(builder: (_) => pantalla, settings: ruta);
  }
}

class _RutaInvalida extends StatelessWidget {
  const _RutaInvalida();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pantalla no disponible')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Regresa al inventario y vuelve a intentarlo.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
