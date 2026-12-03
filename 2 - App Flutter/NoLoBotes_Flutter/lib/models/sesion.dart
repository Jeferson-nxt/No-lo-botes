/// Cuenta familiar: un correo y una contraseña por familia y un perfil por
/// integrante, para saber quién registró o usó cada alimento.
library;

class Familia {
  final String id;
  final String nombre;
  final String correo;
  const Familia({required this.id, required this.nombre, required this.correo});

  factory Familia.fromJson(Map<String, dynamic> json) => Familia(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    correo: json['correo'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'correo': correo,
  };
}

class Perfil {
  final String id;
  final String nombre;
  const Perfil({required this.id, required this.nombre});

  factory Perfil.fromJson(Map<String, dynamic> json) =>
      Perfil(id: json['id'] as String, nombre: json['nombre'] as String);

  Map<String, dynamic> toJson() => {'id': id, 'nombre': nombre};

  String get inicial => nombre.isEmpty
      ? '?'
      : String.fromCharCode(nombre.runes.first).toUpperCase();
}

class Sesion {
  final String token;
  final Familia familia;
  final List<Perfil> perfiles;
  final String? perfilActivoId;

  const Sesion({
    required this.token,
    required this.familia,
    required this.perfiles,
    this.perfilActivoId,
  });

  /// Null si el perfil guardado ya no existe: la app vuelve a preguntar quién es.
  Perfil? get perfilActivo {
    for (final p in perfiles) {
      if (p.id == perfilActivoId) return p;
    }
    return null;
  }

  factory Sesion.fromJson(Map<String, dynamic> json) => Sesion(
    token: json['token'] as String,
    familia: Familia.fromJson(json['familia'] as Map<String, dynamic>),
    perfiles: [
      for (final p in json['perfiles'] as List)
        Perfil.fromJson(p as Map<String, dynamic>),
    ],
    perfilActivoId: json['perfilActivoId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'token': token,
    'familia': familia.toJson(),
    'perfiles': [for (final p in perfiles) p.toJson()],
    'perfilActivoId': perfilActivoId,
  };

  Sesion copiar({List<Perfil>? perfiles, String? perfilActivoId}) => Sesion(
    token: token,
    familia: familia,
    perfiles: perfiles ?? this.perfiles,
    perfilActivoId: perfilActivoId,
  );
}
