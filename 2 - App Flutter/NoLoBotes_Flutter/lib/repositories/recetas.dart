import '../models/receta.dart';
import '../servicios/api_nolobotes.dart' show ApiException;
import '../servicios/api_recetas.dart';
import '../servicios/cache_recetas.dart';
import '../servicios/traductor_ingredientes.dart';

/// Resultado de buscar recetas: o salieron, o hay un motivo que explicar.
sealed class ResultadoRecetas {
  const ResultadoRecetas();
}

class RecetasEncontradas extends ResultadoRecetas {
  final List<Receta> recetas;
  final OrigenDato origen;

  /// Término que se le pidió a la API, ya traducido al inglés.
  final String termino;

  /// Si la tabla de ingredientes reconoció lo que se escribió.
  final bool traducido;

  /// Cuándo se guardó, cuando lo que se muestra viene del teléfono.
  final DateTime? guardadaEn;

  const RecetasEncontradas({
    required this.recetas,
    required this.origen,
    required this.termino,
    required this.traducido,
    this.guardadaEn,
  });
}

class RecetasFallidas extends ResultadoRecetas {
  final String mensaje;
  final int? codigo;
  const RecetasFallidas(this.mensaje, [this.codigo]);
}

sealed class ResultadoDetalle {
  const ResultadoDetalle();
}

class DetalleEncontrado extends ResultadoDetalle {
  final DetalleReceta detalle;
  final OrigenDato origen;
  const DetalleEncontrado(this.detalle, this.origen);
}

class DetalleFallido extends ResultadoDetalle {
  final String mensaje;
  final int? codigo;
  const DetalleFallido(this.mensaje, [this.codigo]);
}

/// Recetas de TheMealDB con una regla sencilla: que la app sirva también sin
/// Internet, igual que en la app Kotlin.
///
/// - Buscar: primero el servicio; si no responde, la última búsqueda guardada.
/// - Abrir una receta: primero lo guardado, porque una receta no cambia; si no
///   está, el servicio, y se guarda para la próxima vez.
class RepositorioRecetas {
  final ApiRecetas api;
  final AlmacenRecetas almacen;

  RepositorioRecetas(this.api, {AlmacenRecetas? almacen})
    : almacen = almacen ?? const AlmacenRecetasNulo();

  Future<ResultadoRecetas> buscar(String ingrediente) async {
    if (ingrediente.trim().isEmpty) {
      return const RecetasFallidas('Escribe un ingrediente.');
    }
    final buscado = terminoParaApi(ingrediente);
    if (buscado.termino.isEmpty) {
      return const RecetasFallidas(
        'Escribe el nombre del ingrediente con letras.',
      );
    }
    try {
      final recetas = await api.buscar(buscado.termino);
      // Si guardar falla (por ejemplo sin espacio) la búsqueda se muestra
      // igual: lo que importa es la respuesta que ya está en la mano.
      await _intentar(
        () => almacen.guardarBusqueda(buscado.termino, recetas),
      );
      return RecetasEncontradas(
        recetas: recetas,
        origen: OrigenDato.servicio,
        termino: buscado.termino,
        traducido: buscado.traducido,
      );
    } on ApiException catch (e) {
      final guardada = await _guardada(buscado.termino);
      if (guardada != null && guardada.recetas.isNotEmpty) {
        return RecetasEncontradas(
          recetas: guardada.recetas,
          origen: OrigenDato.guardado,
          termino: buscado.termino,
          traducido: buscado.traducido,
          guardadaEn: guardada.guardadaEn,
        );
      }
      return RecetasFallidas(e.mensaje, e.codigo);
    }
  }

  Future<ResultadoDetalle> detalle(String id) async {
    final guardado = await _intentar(() => almacen.detalle(id));
    if (guardado != null) {
      return DetalleEncontrado(guardado, OrigenDato.guardado);
    }
    try {
      final detalle = await api.detalle(id);
      if (detalle == null) {
        return const DetalleFallido('Esta receta ya no está disponible.', 404);
      }
      await _intentar(() => almacen.guardarDetalle(detalle));
      return DetalleEncontrado(detalle, OrigenDato.servicio);
    } on ApiException catch (e) {
      return DetalleFallido(e.mensaje, e.codigo);
    }
  }

  Future<PruebaServicio> probarServicio() => api.probar();

  Future<BusquedaGuardada?> _guardada(String termino) =>
      _intentar<BusquedaGuardada?>(() => almacen.busqueda(termino));

  /// Lo guardado en el teléfono es una ayuda, no la fuente: si el almacén
  /// falla, la app sigue con lo que tenga el servicio.
  Future<T?> _intentar<T>(Future<T> Function() accion) async {
    try {
      return await accion();
    } on Exception {
      return null;
    }
  }
}
