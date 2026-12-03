import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import '../models/alimento.dart';
import '../models/sesion.dart';

/// Error comprensible para el usuario, con el código HTTP cuando existe.
class ApiException implements Exception {
  final String mensaje;
  final int? codigo;
  const ApiException(this.mensaje, [this.codigo]);

  @override
  String toString() => mensaje;
}

class EstadoServidor {
  final String servicio;
  final String version;
  final String baseDeDatos;
  final int alimentosActivos;
  const EstadoServidor(
    this.servicio,
    this.version,
    this.baseDeDatos,
    this.alimentosActivos,
  );

  factory EstadoServidor.fromJson(Map<String, dynamic> json) => EstadoServidor(
    json['servicio'] as String? ?? 'NoLoBotes API',
    json['version'] as String? ?? '-',
    json['baseDeDatos'] as String? ?? '-',
    (json['alimentosActivos'] as num?)?.toInt() ?? 0,
  );
}

/// Cliente REST del servidor NoLoBotes (Node.js + Express + PostgreSQL).
/// Cumple el papel que Retrofit tiene en la app Kotlin.
class ApiNoLoBotes {
  /// El emulador ve la PC en 10.0.2.2. Se cambia con
  /// --dart-define=NOLOBOTES_API=http://localhost:3000/api
  static const urlPorDefecto = String.fromEnvironment(
    'NOLOBOTES_API',
    defaultValue: 'http://10.0.2.2:3000/api',
  );

  final http.Client _cliente;
  final Uri base;
  final Duration espera;

  ApiNoLoBotes({
    http.Client? cliente,
    String url = urlPorDefecto,
    this.espera = const Duration(seconds: 15),
  }) : _cliente = cliente ?? http.Client(),
       base = Uri.parse(url.endsWith('/') ? url : '$url/');

  /// Token de la sesión; se envía en cada solicitud que lo necesita.
  String? token;

  /// Se llama cuando el servidor rechaza un token (401).
  Future<void> Function()? alExpirarSesion;

  Map<String, String> get _autorizacion => {
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Map<String, String> get _json => {
    'Content-Type': 'application/json; charset=utf-8',
    ..._autorizacion,
  };

  Sesion _leerSesion(Map<String, dynamic> datos) =>
      Sesion.fromJson({...datos, 'token': datos['token'] ?? token});

  Future<Sesion> registrar({
    required String nombreFamilia,
    required String correo,
    required String clave,
    required String nombrePerfil,
  }) async => _leerSesion(
    await _enviar(
      () => _cliente.post(
        _ruta('auth/registro'),
        headers: _json,
        body: jsonEncode({
          'nombreFamilia': nombreFamilia,
          'correo': correo,
          'clave': clave,
          'nombrePerfil': nombrePerfil,
        }),
      ),
    ),
  );

  Future<Sesion> ingresar(String correo, String clave) async => _leerSesion(
    await _enviar(
      () => _cliente.post(
        _ruta('auth/ingreso'),
        headers: _json,
        body: jsonEncode({'correo': correo, 'clave': clave}),
      ),
    ),
  );

  /// Cambia el ID token de Firebase por una sesión del servidor NoLoBotes.
  ///
  /// El servidor comprueba la firma del token contra las claves públicas de Google y
  /// devuelve el mismo token de sesión que `ingresar`: de aquí en adelante la app no
  /// distingue cómo entró la familia.
  Future<Sesion> ingresarConFirebase(
    String idToken, {
    String? nombreFamilia,
    String? nombrePerfil,
  }) async => _leerSesion(
    await _enviar(
      () => _cliente.post(
        _ruta('auth/firebase'),
        headers: _json,
        body: jsonEncode({
          'idToken': idToken,
          if (nombreFamilia != null && nombreFamilia.isNotEmpty)
            'nombreFamilia': nombreFamilia,
          if (nombrePerfil != null && nombrePerfil.isNotEmpty)
            'nombrePerfil': nombrePerfil,
        }),
      ),
    ),
  );

  Future<Sesion> sesionActual() async => _leerSesion(
    await _enviar(
      () => _cliente.get(_ruta('auth/sesion'), headers: _autorizacion),
    ),
  );

  Future<void> salir() =>
      _enviar(() => _cliente.post(_ruta('auth/salir'), headers: _json));

  Future<Perfil> crearPerfil(String nombre) async => Perfil.fromJson(
    await _enviar(
      () => _cliente.post(
        _ruta('perfiles'),
        headers: _json,
        body: jsonEncode({'nombre': nombre}),
      ),
    ),
  );

  Uri _ruta(String ruta, [Map<String, String>? consulta]) {
    final uri = base.resolve(ruta);
    return consulta == null ? uri : uri.replace(queryParameters: consulta);
  }

  Future<EstadoServidor> estado() async => EstadoServidor.fromJson(
    await _enviar(() => _cliente.get(_ruta('estado'))),
  );

  Future<List<Alimento>> alimentos({bool todos = false}) async {
    final datos = await _enviar(
      () => _cliente.get(
        _ruta('alimentos', {'estado': todos ? 'todos' : 'activos'}),
        headers: _autorizacion,
      ),
    );
    return [for (final a in datos as List) Alimento.fromJson(a)];
  }

  Future<Alimento> crear(Alimento a, {String? perfilId}) async =>
      Alimento.fromJson(
        await _enviar(
          () => _cliente.post(
            _ruta('alimentos'),
            headers: _json,
            body: jsonEncode(a.toJson(perfilId: perfilId)),
          ),
        ),
      );

  Future<Alimento> actualizar(Alimento a) async => Alimento.fromJson(
    await _enviar(
      () => _cliente.put(
        _ruta('alimentos/${a.id}'),
        headers: _json,
        body: jsonEncode(a.toJson(conId: false)),
      ),
    ),
  );

  Future<void> eliminar(String id) => _enviar(
    () => _cliente.delete(_ruta('alimentos/$id'), headers: _autorizacion),
  );

  // ------------------------------------------------------------- fotos (RF-41)

  /// Sube la foto de un alimento. El cuerpo son los bytes de la imagen, no JSON:
  /// el servidor la guarda tal cual y la devuelve en GET /alimentos/{id}/foto.
  Future<void> subirFoto(String id, List<int> bytes, String tipo) => _enviar(
    () => _cliente.put(
      _ruta('alimentos/$id/foto'),
      headers: {'Content-Type': tipo, ..._autorizacion},
      body: bytes,
    ),
  );

  Future<void> borrarFoto(String id) => _enviar(
    () => _cliente.delete(_ruta('alimentos/$id/foto'), headers: _autorizacion),
  );

  /// Dirección de la foto, para dársela a [Image.network].
  ///
  /// [version] se añade como parámetro para que, al reemplazar la foto, el
  /// teléfono pida la nueva en vez de servir la anterior desde su caché.
  Uri urlFoto(String id, {DateTime? version}) => _ruta(
    'alimentos/$id/foto',
    version == null ? null : {'v': '${version.millisecondsSinceEpoch}'},
  );

  /// Encabezados que necesita [Image.network]: la foto pertenece a una familia
  /// y el servidor la pide con sesión, igual que el resto del inventario.
  Map<String, String> get encabezadosDeFoto => Map.unmodifiable(_autorizacion);

  Future<List<Movimiento>> movimientos({String? alimentoId}) async {
    final datos = await _enviar(
      () => _cliente.get(
        _ruta(
          'movimientos',
          alimentoId == null ? null : {'alimentoId': alimentoId},
        ),
        headers: _autorizacion,
      ),
    );
    return [for (final m in datos as List) Movimiento.fromJson(m)];
  }

  Future<Movimiento> registrarMovimiento(Movimiento m) async =>
      Movimiento.fromJson(
        await _enviar(
          () => _cliente.post(
            _ruta('movimientos'),
            headers: _json,
            body: jsonEncode(m.toJson()),
          ),
        ),
      );

  Future<List<ImpactoMensual>> impacto() async {
    final datos = await _enviar(
      () => _cliente.get(_ruta('impacto'), headers: _autorizacion),
    );
    return [for (final i in datos as List) ImpactoMensual.fromJson(i)];
  }

  /// Traduce tiempo agotado, servidor apagado, códigos HTTP y JSON roto
  /// a los mensajes de la tabla del contrato.
  Future<dynamic> _enviar(Future<http.Response> Function() solicitud) async {
    final http.Response respuesta;
    try {
      respuesta = await solicitud().timeout(espera);
    } on TimeoutException {
      throw const ApiException('El servidor tardó demasiado en responder.');
    } on SocketException {
      throw const ApiException(
        'No se pudo conectar con el servidor NoLoBotes.',
      );
    } on http.ClientException {
      throw const ApiException(
        'No se pudo conectar con el servidor NoLoBotes.',
      );
    }
    final codigo = respuesta.statusCode;
    final texto = utf8.decode(respuesta.bodyBytes);
    if (codigo == 401 && token != null) await alExpirarSesion?.call();
    if (codigo >= 200 && codigo < 300) {
      try {
        return texto.isEmpty ? null : jsonDecode(texto);
      } on FormatException {
        throw const ApiException('El servidor devolvió datos no válidos.');
      }
    }
    throw ApiException(_mensajeDeError(codigo, texto), codigo);
  }

  static String _mensajeDeError(int codigo, String texto) {
    final error = _errorDelCuerpo(texto);
    // 503 ya no es solo la base de datos caída: /auth/firebase lo usa para decir que
    // el servidor no tiene Firebase configurado. Se muestra el motivo que da el
    // servidor y, si no viene ninguno, el de la base, que es el caso habitual.
    if (codigo == 503) {
      return '${error ?? 'La base de datos no está disponible. Intenta en un momento'} '
          '($codigo).';
    }
    if (codigo >= 500) return 'Error interno del servidor ($codigo).';
    return '${error ?? 'La solicitud no se pudo completar'} ($codigo).';
  }

  static String? _errorDelCuerpo(String texto) {
    try {
      final cuerpo = jsonDecode(texto);
      if (cuerpo is Map && cuerpo['error'] is String) {
        return cuerpo['error'] as String;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  void cerrar() => _cliente.close();
}
