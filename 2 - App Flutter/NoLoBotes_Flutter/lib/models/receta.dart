/// Modelos de la pantalla Recetas.
///
/// Los datos vienen de TheMealDB (https://www.themealdb.com/api.php), un
/// servicio público de solo lectura. La app solo envía el ingrediente buscado:
/// el inventario de la familia nunca sale del servidor NoLoBotes.
library;

/// De dónde salió lo que se está viendo: del servicio en este momento o de la
/// copia que quedó guardada en el teléfono. La pantalla lo avisa cuando
/// muestra algo guardado, para no hacer pasar por nuevo un dato viejo.
enum OrigenDato { servicio, guardado }

/// Fila de la lista de resultados.
class Receta {
  final String id;
  final String titulo;
  final String? imagen;
  final String? region;

  const Receta({
    required this.id,
    required this.titulo,
    this.imagen,
    this.region,
  });

  /// Respuesta de filter.php. Devuelve null si la receta no trae id: sin id no
  /// se puede abrir su detalle, así que no vale la pena mostrarla.
  static Receta? deTheMealDb(Map<String, dynamic> json) {
    final id = _texto(json['idMeal']);
    if (id == null) return null;
    return Receta(
      id: id,
      titulo: _texto(json['strMeal']) ?? 'Receta $id',
      imagen: _texto(json['strMealThumb']),
      // La API llena strArea o strCountry según la receta.
      region: _texto(json['strArea']) ?? _texto(json['strCountry']),
    );
  }

  factory Receta.fromJson(Map<String, dynamic> json) => Receta(
    id: json['id'] as String,
    titulo: json['titulo'] as String,
    imagen: json['imagen'] as String?,
    region: json['region'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'titulo': titulo,
    'imagen': imagen,
    'region': region,
  };
}

class IngredienteReceta {
  final String nombre;
  final String medida;
  const IngredienteReceta(this.nombre, this.medida);

  factory IngredienteReceta.fromJson(Map<String, dynamic> json) =>
      IngredienteReceta(
        json['nombre'] as String,
        json['medida'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {'nombre': nombre, 'medida': medida};
}

/// Receta completa: con qué se hace y cómo se prepara.
class DetalleReceta {
  final String id;
  final String titulo;
  final String? imagen;
  final String? categoria;
  final String? region;
  final String preparacion;
  final List<IngredienteReceta> ingredientes;
  final String? fuente;

  const DetalleReceta({
    required this.id,
    required this.titulo,
    this.imagen,
    this.categoria,
    this.region,
    this.preparacion = '',
    this.ingredientes = const [],
    this.fuente,
  });

  /// Respuesta de lookup.php: los ingredientes llegan en 20 pares de campos
  /// sueltos (strIngredient1..20 con strMeasure1..20) y casi siempre vienen
  /// vacíos a partir del quinto. Se recorren los 20 y se descartan los huecos.
  static DetalleReceta deTheMealDb(String id, Map<String, dynamic> json) {
    final ingredientes = <IngredienteReceta>[];
    for (var n = 1; n <= 20; n++) {
      final nombre = _texto(json['strIngredient$n']);
      if (nombre == null) continue;
      ingredientes.add(
        IngredienteReceta(nombre, _texto(json['strMeasure$n']) ?? ''),
      );
    }
    return DetalleReceta(
      id: _texto(json['idMeal']) ?? id,
      titulo: _texto(json['strMeal']) ?? 'Receta $id',
      imagen: _texto(json['strMealThumb']),
      categoria: _texto(json['strCategory']),
      region: _texto(json['strArea']) ?? _texto(json['strCountry']),
      preparacion: _texto(json['strInstructions']) ?? '',
      ingredientes: ingredientes,
      fuente: _texto(json['strSource']),
    );
  }

  factory DetalleReceta.fromJson(Map<String, dynamic> json) => DetalleReceta(
    id: json['id'] as String,
    titulo: json['titulo'] as String,
    imagen: json['imagen'] as String?,
    categoria: json['categoria'] as String?,
    region: json['region'] as String?,
    preparacion: json['preparacion'] as String? ?? '',
    ingredientes: [
      for (final i in json['ingredientes'] as List? ?? const [])
        IngredienteReceta.fromJson(i as Map<String, dynamic>),
    ],
    fuente: json['fuente'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'titulo': titulo,
    'imagen': imagen,
    'categoria': categoria,
    'region': region,
    'preparacion': preparacion,
    'ingredientes': [for (final i in ingredientes) i.toJson()],
    'fuente': fuente,
  };
}

/// Texto limpio, o null si el campo venía vacío, en blanco o no era texto.
/// TheMealDB usa las tres formas para decir «este campo no aplica».
String? _texto(Object? valor) {
  if (valor is! String) return null;
  final limpio = valor.trim();
  return limpio.isEmpty ? null : limpio;
}
