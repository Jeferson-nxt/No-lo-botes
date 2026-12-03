import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Dónde se recuerda la sesión entre aperturas de la app.
/// Las pruebas usan una versión en memoria.
abstract class AlmacenSesion {
  Future<Map<String, dynamic>?> leer();
  Future<void> guardar(Map<String, dynamic> datos);
  Future<void> borrar();
}

class AlmacenPreferencias implements AlmacenSesion {
  static const _clave = 'nolobotes_sesion';

  @override
  Future<Map<String, dynamic>?> leer() async {
    final preferencias = await SharedPreferences.getInstance();
    final texto = preferencias.getString(_clave);
    if (texto == null) return null;
    try {
      return jsonDecode(texto) as Map<String, dynamic>;
    } catch (_) {
      // Texto corrupto o de un formato que ya no se entiende: se borra para que
      // la app no vuelva a tropezar con él cada vez que abre.
      await preferencias.remove(_clave);
      return null;
    }
  }

  @override
  Future<void> guardar(Map<String, dynamic> datos) async {
    final preferencias = await SharedPreferences.getInstance();
    await preferencias.setString(_clave, jsonEncode(datos));
  }

  @override
  Future<void> borrar() async {
    final preferencias = await SharedPreferences.getInstance();
    await preferencias.remove(_clave);
  }
}
