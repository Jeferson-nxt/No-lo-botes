import 'package:flutter/foundation.dart';

import '../models/ajustes.dart';
import 'preferencias_ajustes.dart';

/// Tema y orden del inventario. Equivale a la parte de `SettingsViewModel`
/// que guarda las preferencias en la app Kotlin.
///
/// Avisa a la interfaz con [ChangeNotifier]: al cambiar el tema se reconstruye
/// toda la app, y al cambiar el orden, el inventario.
class ControladorAjustes extends ChangeNotifier {
  final AlmacenAjustes almacen;

  ControladorAjustes({required this.almacen});

  Ajustes _ajustes = const Ajustes();
  Ajustes get ajustes => _ajustes;

  bool _cargado = false;

  /// Si ya se leyó lo guardado. Antes de eso se usan los valores por defecto,
  /// así la app abre sin esperar al disco.
  bool get cargado => _cargado;

  Future<void> cargar() async {
    try {
      _ajustes = await almacen.leer();
    } on Exception {
      // Preferencias ilegibles: se sigue con los valores por defecto, que es
      // mejor que no abrir la app por un ajuste.
      _ajustes = const Ajustes();
    }
    _cargado = true;
    notifyListeners();
  }

  Future<void> cambiarTema(bool oscuro) =>
      _fijar(_ajustes.copiar(temaOscuro: oscuro));

  Future<void> cambiarOrden(OrdenInventario orden) =>
      _fijar(_ajustes.copiar(orden: orden));

  Future<void> _fijar(Ajustes nuevos) async {
    if (nuevos == _ajustes) return;
    _ajustes = nuevos;
    notifyListeners();
    // Se avisa antes de guardar para que la pantalla responda al instante; si
    // el guardado falla, el cambio vale para esta sesión y no se pierde la
    // app por ello.
    try {
      await almacen.guardar(nuevos);
    } on Exception {
      // Sin almacén el ajuste no sobrevive al cierre, y eso es aceptable.
    }
  }
}
