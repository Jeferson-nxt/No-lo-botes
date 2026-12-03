import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nolobotes/app/nolobotes_app.dart';
import 'package:nolobotes/repositories/inventario.dart';
import 'package:nolobotes/servicios/almacen_local.dart';
import 'package:nolobotes/servicios/almacen_sesion.dart';
import 'package:nolobotes/servicios/api_nolobotes.dart';
import 'package:nolobotes/servicios/autenticacion_firebase.dart';
import 'package:nolobotes/servicios/controlador_ajustes.dart';
import 'package:nolobotes/servicios/controlador_avisos.dart';
import 'package:nolobotes/servicios/controlador_sesion.dart';
import 'package:nolobotes/servicios/fotos.dart';
import 'package:nolobotes/servicios/notificador_avisos.dart';
import 'package:nolobotes/servicios/preferencias_ajustes.dart';
import 'package:nolobotes/servicios/preferencias_avisos.dart';

import 'recetas_simuladas.dart';

/// Cambia de pestaña en la barra de abajo. Se apunta a la etiqueta dentro de
/// la barra, porque tocar la barra entera caería entre dos destinos.
Future<void> irAPestana(WidgetTester tester, String etiqueta) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(etiqueta),
    ),
  );
  await tester.pumpAndSettle();
}

/// Firebase Authentication de mentira: no necesita proyecto, red ni plugin nativo.
/// Comprueba la contraseña como lo haría Firebase y entrega un ID token de prueba
/// que [ServidorSimulado] reconoce.
class FirebaseFalso implements AutenticacionFirebase {
  static const idToken = 'id-token-de-firebase';

  /// Cuentas que existen en este Firebase: correo → contraseña.
  final Map<String, String> cuentas;

  @override
  final bool disponible;

  /// Qué pasó, para comprobar en las pruebas que la app usó la vía correcta.
  final List<String> llamadas = [];

  FirebaseFalso({
    this.disponible = true,
    Map<String, String>? cuentas,
  }) : cuentas = cuentas ?? {'demo@nolobotes.test': 'Demo1234'};

  @override
  Future<String> entrar(String correo, String clave) async {
    llamadas.add('entrar $correo');
    if (cuentas[correo] != clave) {
      throw const ErrorAutenticacion('Correo o contraseña incorrectos en Firebase.');
    }
    return idToken;
  }

  @override
  Future<String> crearCuenta(String correo, String clave) async {
    llamadas.add('crearCuenta $correo');
    if (cuentas.containsKey(correo)) {
      throw const ErrorAutenticacion(
        'Ese correo ya tiene cuenta en Firebase. Usa «Entrar con Firebase».',
      );
    }
    if (clave.length < 6) {
      throw const ErrorAutenticacion(
        'La contraseña de Firebase debe tener al menos 6 caracteres.',
      );
    }
    cuentas[correo] = clave;
    return idToken;
  }

  @override
  Future<void> salir() async => llamadas.add('salir');
}

/// Cámara y galería de mentira: devuelven una foto fija sin pedir permisos.
/// [cancela] simula que la persona cerró la cámara sin tomar nada.
class SelectorFalso implements SelectorDeFotos {
  /// PNG de 1x1 transparente: bytes de verdad, para que `Image.memory` los
  /// pueda decodificar igual que una foto real.
  static const bytes = [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, //
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, //
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
    0x42, 0x60, 0x82,
  ];
  bool cancela;
  final List<String> llamadas = [];

  SelectorFalso({this.cancela = false});

  @override
  bool get disponible => true;

  @override
  Future<FotoElegida?> tomarConCamara() async {
    llamadas.add('camara');
    return cancela ? null : const FotoElegida(bytes, 'image/jpeg');
  }

  @override
  Future<FotoElegida?> elegirDeGaleria() async {
    llamadas.add('galeria');
    return cancela ? null : const FotoElegida(bytes, 'image/png');
  }
}

class AlmacenEnMemoria implements AlmacenSesion {
  Map<String, dynamic>? datos;
  AlmacenEnMemoria([this.datos]);

  @override
  Future<Map<String, dynamic>?> leer() async => datos;

  @override
  Future<void> guardar(Map<String, dynamic> nuevos) async => datos = nuevos;

  @override
  Future<void> borrar() async => datos = null;
}

/// Servidor NoLoBotes en memoria para las pruebas: responde como el Express
/// real (CONTRATO_API.md) sin red ni PostgreSQL.
class ServidorSimulado {
  static const tokenValido = 'token-de-prueba-de-la-familia';
  static const familia = {
    'id': 'f1',
    'nombre': 'Familia Demo',
    'correo': 'demo@nolobotes.test',
  };

  final alimentos = <Map<String, dynamic>>[];
  final movimientos = <Map<String, dynamic>>[];
  final perfiles = <Map<String, dynamic>>[
    {'id': 'p1', 'nombre': 'Ana'},
    {'id': 'p2', 'nombre': 'Luis'},
  ];
  final solicitudes = <String>[];
  bool apagado = false;

  /// Simula que el servidor dejó de aceptar el token.
  bool tokenVencido = false;

  /// Simula un servidor sin FIREBASE_PROJECT_ID: /auth/firebase responde 503.
  bool firebaseSinConfigurar = false;

  /// Fotos guardadas, por id de alimento, con el tipo que llegó.
  final fotos = <String, List<int>>{};
  final tiposDeFoto = <String, String>{};

  /// Simula que guardar la foto falla aunque el alimento sí se guarde.
  bool fotoFalla = false;

  String? _nombrePerfil(Object? id) {
    for (final p in perfiles) {
      if (p['id'] == id) return p['nombre'] as String;
    }
    return null;
  }

  late final cliente = MockClient((r) async {
    solicitudes.add('${r.method} ${r.url.path}');
    if (apagado) throw http.ClientException('Conexión rechazada', r.url);
    final ruta = r.url.pathSegments.skip(1).toList(); // sin «api»
    // El cuerpo de una foto son bytes, no JSON: decodificarlo reventaría.
    final esFoto =
        ruta.length == 3 && ruta.first == 'alimentos' && ruta.last == 'foto';
    final cuerpo = (esFoto || r.bodyBytes.isEmpty) ? null : jsonDecode(r.body);

    // Rutas públicas.
    switch ((r.method, ruta)) {
      case ('GET', ['estado']):
        return _json(200, {
          'servicio': 'NoLoBotes API',
          'version': '1.1.0',
          'estado': 'OK',
          'baseDeDatos': 'OK',
          'alimentosActivos': alimentos.where((a) => a['activo']).length,
        });
      case ('POST', ['auth', 'ingreso']):
        if (cuerpo['correo'] != familia['correo'] ||
            cuerpo['clave'] != 'Demo1234') {
          return _json(401, {'error': 'Correo o contraseña incorrectos'});
        }
        return _json(200, {
          'token': tokenValido,
          'familia': familia,
          'perfiles': perfiles,
        });
      // El servidor verifica el ID token y devuelve la misma sesión que /auth/ingreso.
      case ('POST', ['auth', 'firebase']):
        if (cuerpo['idToken'] != FirebaseFalso.idToken) {
          return _json(401, {
            'error': 'La firma del token de Firebase no es válida',
          });
        }
        if (firebaseSinConfigurar) {
          return _json(503, {
            'error':
                'Este servidor no tiene Firebase configurado. Entra con tu correo y contraseña',
          });
        }
        // Primera vez: la familia se crea con los nombres que propone la app.
        if (cuerpo['nombreFamilia'] != null) {
          perfiles
            ..clear()
            ..add({'id': 'p9', 'nombre': cuerpo['nombrePerfil'] ?? 'Integrante'});
          return _json(201, {
            'token': tokenValido,
            'familia': {
              'id': 'f3',
              'nombre': cuerpo['nombreFamilia'],
              'correo': familia['correo'],
            },
            'perfiles': perfiles,
          });
        }
        return _json(200, {
          'token': tokenValido,
          'familia': familia,
          'perfiles': perfiles,
        });
      case ('POST', ['auth', 'registro']):
        if (cuerpo['correo'] == familia['correo']) {
          return _json(409, {'error': 'Ya existe una familia con ese correo'});
        }
        perfiles
          ..clear()
          ..add({'id': 'p9', 'nombre': cuerpo['nombrePerfil']});
        return _json(201, {
          'token': tokenValido,
          'familia': {
            'id': 'f2',
            'nombre': cuerpo['nombreFamilia'],
            'correo': cuerpo['correo'],
          },
          'perfiles': perfiles,
        });
    }

    // Todo lo demás exige la sesión.
    if (tokenVencido || r.headers['Authorization'] != 'Bearer $tokenValido') {
      return _json(401, {'error': 'Tu sesión terminó. Inicia sesión otra vez'});
    }
    switch ((r.method, ruta)) {
      case ('GET', ['auth', 'sesion']):
        return _json(200, {'familia': familia, 'perfiles': perfiles});
      case ('POST', ['auth', 'salir']):
        return _json(200, {'mensaje': 'Sesión cerrada'});
      case ('POST', ['perfiles']):
        final nuevo = {
          'id': 'p${perfiles.length + 1}',
          'nombre': cuerpo['nombre'],
        };
        perfiles.add(nuevo);
        return _json(201, nuevo);
      case ('GET', ['alimentos']):
        return _json(200, alimentos.where((a) => a['activo']).toList());
      case ('POST', ['alimentos']):
        if ((cuerpo['nombre'] as String).isEmpty) {
          return _json(400, {'error': 'El nombre es obligatorio'});
        }
        if (alimentos.any((a) => a['id'] == cuerpo['id'])) {
          return _json(409, {
            'error': 'Ya existe un alimento con id ${cuerpo['id']}',
          });
        }
        final nuevo = {
          ...Map<String, dynamic>.of(cuerpo),
          'registradoPor': _nombrePerfil(cuerpo['perfilId']),
        };
        alimentos.add(nuevo);
        return _json(201, nuevo);
      case ('PUT', ['alimentos', final id]):
        final i = alimentos.indexWhere((a) => a['id'] == id);
        if (i < 0) {
          return _json(404, {'error': 'No existe un alimento con id $id'});
        }
        alimentos[i] = {
          ...cuerpo,
          'id': id,
          'registradoPor': alimentos[i]['registradoPor'],
          // Editar los datos no toca la foto.
          'tieneFoto': alimentos[i]['tieneFoto'] ?? false,
          'fotoActualizadaEn': alimentos[i]['fotoActualizadaEn'],
        };
        return _json(200, alimentos[i]);
      case ('DELETE', ['alimentos', final id]):
        if (movimientos.any((m) => m['alimentoId'] == id)) {
          return _json(409, {
            'error':
                'El alimento tiene retiros registrados: no se puede eliminar, solo retirar',
          });
        }
        alimentos.removeWhere((a) => a['id'] == id);
        fotos.remove(id);
        return _json(200, {'mensaje': 'eliminado', 'id': id});
      // ------------------------------------------------------- fotos (RF-41)
      case ('PUT', ['alimentos', final id, 'foto']):
        if (fotoFalla) {
          return _json(503, {'error': 'No se pudo guardar la foto'});
        }
        final i = alimentos.indexWhere((a) => a['id'] == id);
        if (i < 0) {
          return _json(404, {'error': 'No existe un alimento con id $id'});
        }
        fotos[id] = r.bodyBytes;
        tiposDeFoto[id] = r.headers['content-type'] ?? '';
        alimentos[i]['tieneFoto'] = true;
        alimentos[i]['fotoActualizadaEn'] = DateTime.now().toIso8601String();
        return _json(200, {'mensaje': 'Foto guardada', 'bytes': r.bodyBytes.length});
      case ('GET', ['alimentos', final id, 'foto']):
        final bytes = fotos[id];
        if (bytes == null) {
          return _json(404, {'error': 'Ese alimento no tiene foto'});
        }
        return http.Response.bytes(bytes, 200, headers: {
          'content-type': tiposDeFoto[id] ?? 'image/jpeg',
        });
      case ('DELETE', ['alimentos', final id, 'foto']):
        if (fotos.remove(id) == null) {
          return _json(404, {'error': 'Ese alimento no tiene foto'});
        }
        final j = alimentos.indexWhere((a) => a['id'] == id);
        if (j >= 0) {
          alimentos[j]['tieneFoto'] = false;
          alimentos[j]['fotoActualizadaEn'] = null;
        }
        return _json(200, {'mensaje': 'Foto eliminada', 'id': id});
      case ('GET', ['movimientos']):
        final id = r.url.queryParameters['alimentoId'];
        return _json(
          200,
          movimientos
              .where((m) => id == null || m['alimentoId'] == id)
              .toList(),
        );
      case ('POST', ['movimientos']):
        if (movimientos.any((m) => m['id'] == cuerpo['id'])) {
          return _json(409, {'error': 'Ya existe un retiro con id ${cuerpo['id']}'});
        }
        final nuevo = {
          ...Map<String, dynamic>.of(cuerpo),
          'perfil': _nombrePerfil(cuerpo['perfilId']),
        };
        movimientos.add(nuevo);
        return _json(201, nuevo);
      case ('GET', ['impacto']):
        return _json(200, []);
    }
    return _json(404, {'error': 'Ruta no encontrada'});
  });

  RepositorioInventario repositorio({AlmacenLocalInventario? local}) =>
      RepositorioInventario(
        ApiNoLoBotes(cliente: cliente, url: 'http://prueba/api')
          ..token = tokenValido,
        local: local,
      );

  /// Sesión ya iniciada con el perfil Ana, como una app que se vuelve a abrir.
  static Map<String, dynamic> sesionGuardada({String? perfil = 'p1'}) => {
    'token': tokenValido,
    'familia': familia,
    'perfiles': [
      {'id': 'p1', 'nombre': 'Ana'},
      {'id': 'p2', 'nombre': 'Luis'},
    ],
    'perfilActivoId': perfil,
  };

  late final almacen = AlmacenEnMemoria(sesionGuardada());

  /// El servicio de recetas que verá la app. Una prueba puede apagarlo o
  /// cambiar sus recetas antes de llamar a [app].
  final servicioRecetas = ServicioRecetasFalso();

  /// Los ajustes de esta app, para que una prueba pueda leer o fijar el tema
  /// y el orden del inventario.
  final ajustes = ControladorAjustes(almacen: AlmacenAjustesMemoria());

  /// La app completa contra este servidor. Con [sinSesion] arranca en el ingreso.
  /// Con [firebase] la pantalla de ingreso ofrece además la vía de Firebase.
  /// Con [selectorDeFotos] el formulario ofrece poner foto al alimento.
  NoLoBotesApp app({
    bool sinSesion = false,
    AutenticacionFirebase? firebase,
    SelectorDeFotos? selectorDeFotos,
  }) {
    if (sinSesion) almacen.datos = null;
    final api = ApiNoLoBotes(cliente: cliente, url: 'http://prueba/api');
    final repositorio = RepositorioInventario(api);
    return NoLoBotesApp(
      selectorDeFotos: selectorDeFotos ?? const SelectorNulo(),
      repositorio: repositorio,
      sesion: ControladorSesion(
        api: api,
        almacen: almacen,
        repositorio: repositorio,
        firebase: firebase ?? const AutenticacionFirebaseNula(),
      ),
      // Las pruebas no tocan las notificaciones del sistema.
      avisos: ControladorAvisos(
        almacen: AlmacenAvisosMemoria(),
        notificador: const NotificadorNulo(),
      ),
      recetas: servicioRecetas.repositorio(),
      ajustes: ajustes,
    );
  }

  static http.Response _json(int codigo, Object cuerpo) => http.Response.bytes(
    utf8.encode(jsonEncode(cuerpo)),
    codigo,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  /// Alimento con el formato exacto del servidor (cantidad numérica, fechas AAAA-MM-DD).
  static Map<String, dynamic> alimento(
    String id,
    String nombre,
    String vence, {
    double cantidad = 1,
    int categoriaId = 1,
    String? registradoPor,
    bool tieneFoto = false,
  }) => {
    'id': id,
    'categoriaId': categoriaId,
    'nombre': nombre,
    'cantidad': cantidad,
    'unidad': 'kg',
    'ubicacion': 'Refrigerador',
    'fechaIngreso': '2026-11-01',
    'fechaVencimiento': vence,
    'activo': true,
    'registradoPor': registradoPor,
    'tieneFoto': tieneFoto,
    'fotoActualizadaEn': tieneFoto ? '2026-11-10T12:00:00.000Z' : null,
  };

  /// Alimento que ya tiene foto, con la imagen puesta en el servidor.
  Map<String, dynamic> conFoto(
    String id,
    String nombre,
    String vence, {
    String tipo = 'image/jpeg',
  }) {
    fotos[id] = SelectorFalso.bytes;
    tiposDeFoto[id] = tipo;
    return alimento(id, nombre, vence, tieneFoto: true);
  }
}
