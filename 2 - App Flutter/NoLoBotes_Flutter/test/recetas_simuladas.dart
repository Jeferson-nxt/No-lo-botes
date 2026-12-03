import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nolobotes/repositories/recetas.dart';
import 'package:nolobotes/servicios/api_recetas.dart';
import 'package:nolobotes/servicios/cache_recetas.dart';

/// TheMealDB en memoria para las pruebas: responde con la misma forma que el
/// servicio real ({"meals": [...]} o {"meals": null}) sin salir a Internet.
class ServicioRecetasFalso {
  /// Recetas por término de búsqueda, ya en inglés como las pide la API.
  final Map<String, List<Map<String, dynamic>>> porIngrediente = {
    'chicken': [
      resumen('52940', 'Brown Stew Chicken', region: 'Jamaican'),
      resumen('52846', 'Chicken Alfredo Primavera', region: 'Italian'),
    ],
    'tomato': [resumen('52770', 'Spaghetti Bolognese', region: 'Italian')],
  };

  /// Detalles por id. Lo que no esté aquí se responde como «no existe».
  final Map<String, Map<String, dynamic>> detalles = {
    '52940': detalle(
      '52940',
      'Brown Stew Chicken',
      region: 'Jamaican',
      categoria: 'Chicken',
      ingredientes: {'Chicken': '1 whole', 'Tomato': '1 chopped'},
      pasos: 'Sazona el pollo y dóralo. Añade el tomate y cocina a fuego bajo.',
    ),
  };

  /// Qué se pidió, para comprobar que la app tradujo bien el ingrediente.
  final consultas = <String>[];

  /// Simula que no hay Internet.
  bool sinConexion = false;

  /// Simula una respuesta de error del servicio.
  int? codigoDeError;

  late final cliente = MockClient((solicitud) async {
    final ruta = solicitud.url.pathSegments.last;
    final parametro = solicitud.url.queryParameters['i'] ?? '';
    consultas.add('$ruta?i=$parametro');
    if (sinConexion) {
      throw http.ClientException('Sin conexión', solicitud.url);
    }
    if (codigoDeError case final codigo?) {
      return _json(codigo, {'error': 'de prueba'});
    }
    if (ruta == 'filter.php') {
      final encontradas = porIngrediente[parametro];
      // Así responde TheMealDB cuando no hay resultados: meals en null.
      return _json(200, {'meals': encontradas});
    }
    if (ruta == 'lookup.php') {
      final encontrada = detalles[parametro];
      return _json(200, {
        'meals': encontrada == null ? null : [encontrada],
      });
    }
    return _json(404, {'error': 'Ruta no encontrada'});
  });

  ApiRecetas api() =>
      ApiRecetas(cliente: cliente, url: 'http://recetas-de-prueba/');

  RepositorioRecetas repositorio({AlmacenRecetas? almacen}) =>
      RepositorioRecetas(api(), almacen: almacen ?? AlmacenRecetasMemoria());

  /// Fila de filter.php.
  static Map<String, dynamic> resumen(
    String id,
    String nombre, {
    String? region,
  }) => {
    'idMeal': id,
    'strMeal': nombre,
    'strMealThumb': 'http://recetas-de-prueba/$id.jpg',
    'strArea': region,
  };

  /// Fila de lookup.php, con los 20 pares de campos de ingrediente.
  static Map<String, dynamic> detalle(
    String id,
    String nombre, {
    String? region,
    String? categoria,
    Map<String, String> ingredientes = const {},
    String pasos = '',
  }) {
    final fila = <String, dynamic>{
      'idMeal': id,
      'strMeal': nombre,
      'strMealThumb': 'http://recetas-de-prueba/$id.jpg',
      'strArea': region,
      'strCategory': categoria,
      'strInstructions': pasos,
    };
    final lista = ingredientes.entries.toList();
    for (var n = 1; n <= 20; n++) {
      final tiene = n <= lista.length;
      fila['strIngredient$n'] = tiene ? lista[n - 1].key : '';
      fila['strMeasure$n'] = tiene ? lista[n - 1].value : ' ';
    }
    return fila;
  }

  static http.Response _json(int codigo, Object cuerpo) => http.Response.bytes(
    utf8.encode(jsonEncode(cuerpo)),
    codigo,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}
