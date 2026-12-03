import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import '../models/receta.dart';
import 'api_nolobotes.dart' show ApiException;

/// Resultado de probar el servicio, para la pantalla de Ajustes: qué se pidió,
/// qué respondió y cuánto tardó. Es la evidencia de una consulta real.
class PruebaServicio {
  final String metodo;
  final String ruta;
  final int? codigo;
  final int milisegundos;
  final String mensaje;

  const PruebaServicio({
    required this.metodo,
    required this.ruta,
    required this.codigo,
    required this.milisegundos,
    required this.mensaje,
  });

  String get descripcion =>
      '$metodo /$ruta\n'
      'Código: ${codigo ?? 'sin respuesta'} · $milisegundos ms\n'
      '$mensaje';
}

/// Cliente de TheMealDB, el servicio público de recetas.
///
/// Solo lectura: las dos consultas son GET y devuelven JSON con la forma
/// {"meals": [...]} o {"meals": null} cuando no hay resultados.
class ApiRecetas {
  /// Se puede cambiar al compilar con
  /// --dart-define=RECETAS_API=https://otro-servicio/
  static const urlPorDefecto = String.fromEnvironment(
    'RECETAS_API',
    defaultValue: 'https://www.themealdb.com/api/json/v1/1/',
  );

  final http.Client _cliente;
  final Uri base;
  final Duration espera;

  ApiRecetas({
    http.Client? cliente,
    String url = urlPorDefecto,
    this.espera = const Duration(seconds: 15),
  }) : _cliente = cliente ?? http.Client(),
       base = Uri.parse(url.endsWith('/') ? url : '$url/');

  /// GET filter.php?i={ingrediente}: id, nombre e imagen de cada receta.
  Future<List<Receta>> buscar(String termino) async {
    final datos = await _pedir('filter.php', {'i': termino});
    return [for (final fila in _recetas(datos)) ?Receta.deTheMealDb(fila)];
  }

  /// GET lookup.php?i={id}: la receta completa. Null si el servicio no la
  /// tiene, que es su forma de responder «no existe».
  Future<DetalleReceta?> detalle(String id) async {
    final datos = await _pedir('lookup.php', {'i': id});
    final filas = _recetas(datos);
    if (filas.isEmpty) return null;
    return DetalleReceta.deTheMealDb(id, filas.first);
  }

  /// Consulta de prueba para Ajustes. Nunca lanza: un fallo también es un
  /// resultado que hay que poder mostrar.
  Future<PruebaServicio> probar() async {
    const ruta = 'filter.php?i=chicken';
    final reloj = Stopwatch()..start();
    try {
      final recetas = await buscar('chicken');
      return PruebaServicio(
        metodo: 'GET',
        ruta: ruta,
        codigo: 200,
        milisegundos: reloj.elapsedMilliseconds,
        mensaje: '200 OK · ${recetas.length} recetas en la respuesta',
      );
    } on ApiException catch (e) {
      return PruebaServicio(
        metodo: 'GET',
        ruta: ruta,
        codigo: e.codigo,
        milisegundos: reloj.elapsedMilliseconds,
        mensaje: e.mensaje,
      );
    }
  }

  /// La lista de recetas de la respuesta. {"meals": null} significa que no hay
  /// resultados, no que haya un error: se devuelve una lista vacía.
  List<Map<String, dynamic>> _recetas(Object? datos) {
    if (datos is! Map) return const [];
    final meals = datos['meals'];
    if (meals is! List) return const [];
    return [
      for (final fila in meals)
        if (fila is Map<String, dynamic>) fila,
    ];
  }

  /// Traduce tiempo agotado, falta de conexión, códigos HTTP y JSON roto a los
  /// mismos mensajes que usa el resto de la app.
  Future<Object?> _pedir(String ruta, Map<String, String> parametros) async {
    final http.Response respuesta;
    try {
      respuesta = await _cliente
          .get(base.resolve(ruta).replace(queryParameters: parametros))
          .timeout(espera);
    } on TimeoutException {
      throw const ApiException('El servicio de recetas tardó demasiado.');
    } on SocketException {
      throw const ApiException('Sin conexión con el servicio de recetas.');
    } on http.ClientException {
      throw const ApiException('Sin conexión con el servicio de recetas.');
    }
    final codigo = respuesta.statusCode;
    if (codigo < 200 || codigo >= 300) {
      throw ApiException(mensajeHttp(codigo), codigo);
    }
    try {
      final texto = utf8.decode(respuesta.bodyBytes);
      return texto.isEmpty ? null : jsonDecode(texto);
    } on FormatException {
      throw const ApiException('El servicio devolvió datos no válidos.');
    }
  }

  void cerrar() => _cliente.close();
}

/// Códigos HTTP en palabras que la familia entienda. Igual que HttpErrors en
/// la app Kotlin.
String mensajeHttp(int codigo) => switch (codigo) {
  400 || 422 => 'La solicitud no es válida ($codigo).',
  401 || 403 => 'El servicio rechazó el acceso ($codigo).',
  404 => 'No se encontró la receta (404).',
  408 => 'El servicio tardó demasiado (408).',
  429 => 'Demasiadas solicitudes; intenta en un momento (429).',
  >= 500 && < 600 => 'El servicio de recetas no está disponible ($codigo).',
  _ => 'La solicitud no pudo completarse ($codigo).',
};
