import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/receta.dart';

/// Una búsqueda que quedó guardada en el teléfono, con la fecha en que se
/// trajo del servicio. La fecha se muestra para que nadie confunda una copia
/// vieja con lo que el servicio responde ahora.
class BusquedaGuardada {
  final List<Receta> recetas;
  final DateTime guardadaEn;
  const BusquedaGuardada(this.recetas, this.guardadaEn);
}

/// Dónde se guardan las recetas para poder abrirlas sin Internet.
///
/// En la app Kotlin esto es una tabla de Room; aquí basta con el mismo
/// almacén de preferencias que ya usa la app, porque son pocos datos y solo
/// de lectura. Las pruebas usan [AlmacenRecetasMemoria].
abstract class AlmacenRecetas {
  Future<BusquedaGuardada?> busqueda(String termino);
  Future<void> guardarBusqueda(String termino, List<Receta> recetas);
  Future<DetalleReceta?> detalle(String id);
  Future<void> guardarDetalle(DetalleReceta detalle);
}

class AlmacenRecetasPreferencias implements AlmacenRecetas {
  static const _prefijoBusqueda = 'recetas_busqueda_';
  static const _prefijoDetalle = 'recetas_detalle_';

  /// Cuántas búsquedas y recetas se conservan. Al pasarse se borra la más
  /// antigua: guardar sin límite llenaría el teléfono con el uso de meses.
  static const guardadasComoMaximo = 20;

  @override
  Future<BusquedaGuardada?> busqueda(String termino) async {
    final guardado = await _leer('$_prefijoBusqueda$termino');
    if (guardado == null) return null;
    final recetas = guardado['recetas'];
    final fecha = DateTime.tryParse(guardado['guardadaEn'] as String? ?? '');
    if (recetas is! List || fecha == null) return null;
    return BusquedaGuardada([
      for (final r in recetas) Receta.fromJson(r as Map<String, dynamic>),
    ], fecha);
  }

  @override
  Future<void> guardarBusqueda(String termino, List<Receta> recetas) =>
      _escribir(_prefijoBusqueda, termino, {
        'recetas': [for (final r in recetas) r.toJson()],
        'guardadaEn': DateTime.now().toIso8601String(),
      });

  @override
  Future<DetalleReceta?> detalle(String id) async {
    final guardado = await _leer('$_prefijoDetalle$id');
    return guardado == null ? null : DetalleReceta.fromJson(guardado);
  }

  @override
  Future<void> guardarDetalle(DetalleReceta detalle) =>
      _escribir(_prefijoDetalle, detalle.id, detalle.toJson());

  /// Lo guardado con esa clave, o null si no hay nada o quedó ilegible (por
  /// ejemplo si la escritura se cortó): se descarta y se vuelve a pedir.
  Future<Map<String, dynamic>?> _leer(String clave) async {
    final preferencias = await SharedPreferences.getInstance();
    final texto = preferencias.getString(clave);
    if (texto == null) return null;
    try {
      final datos = jsonDecode(texto);
      return datos is Map<String, dynamic> ? datos : null;
    } on FormatException {
      await preferencias.remove(clave);
      return null;
    }
  }

  Future<void> _escribir(
    String prefijo,
    String nombre,
    Map<String, dynamic> datos,
  ) async {
    final preferencias = await SharedPreferences.getInstance();
    final clave = '$prefijo$nombre';
    await preferencias.setString(clave, jsonEncode(datos));
    // Las claves se recorren en el orden en que se escribieron, así que las
    // de más arriba son las más antiguas.
    final suyas = preferencias
        .getKeys()
        .where((k) => k.startsWith(prefijo))
        .toList();
    for (var i = 0; i < suyas.length - guardadasComoMaximo; i++) {
      await preferencias.remove(suyas[i]);
    }
  }
}

/// Versión en memoria para las pruebas.
class AlmacenRecetasMemoria implements AlmacenRecetas {
  final Map<String, BusquedaGuardada> busquedas = {};
  final Map<String, DetalleReceta> detalles = {};

  @override
  Future<BusquedaGuardada?> busqueda(String termino) async =>
      busquedas[termino];

  @override
  Future<void> guardarBusqueda(String termino, List<Receta> recetas) async {
    busquedas[termino] = BusquedaGuardada(recetas, DateTime.now());
  }

  @override
  Future<DetalleReceta?> detalle(String id) async => detalles[id];

  @override
  Future<void> guardarDetalle(DetalleReceta detalle) async {
    detalles[detalle.id] = detalle;
  }
}

/// Almacén que no guarda nada: para cuando la app corre sin preferencias.
class AlmacenRecetasNulo implements AlmacenRecetas {
  const AlmacenRecetasNulo();

  @override
  Future<BusquedaGuardada?> busqueda(String termino) async => null;

  @override
  Future<void> guardarBusqueda(String termino, List<Receta> recetas) async {}

  @override
  Future<DetalleReceta?> detalle(String id) async => null;

  @override
  Future<void> guardarDetalle(DetalleReceta detalle) async {}
}
