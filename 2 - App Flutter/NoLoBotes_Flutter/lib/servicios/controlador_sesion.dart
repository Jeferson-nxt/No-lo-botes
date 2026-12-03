import 'package:flutter/foundation.dart';

import '../models/sesion.dart';
import '../repositories/inventario.dart';
import 'almacen_sesion.dart';
import 'api_nolobotes.dart';
import 'autenticacion_firebase.dart';

/// Estado de la cuenta familiar. Las pantallas lo escuchan por ProveedorSesion:
/// sin sesión se muestra el ingreso; sin perfil, el selector; si no, la app.
class ControladorSesion extends ChangeNotifier {
  final ApiNoLoBotes api;
  final AlmacenSesion almacen;
  final RepositorioInventario repositorio;

  /// Firebase Authentication (RF-23): la segunda forma de entrar. Por defecto no está
  /// disponible; solo lo está si la app se compiló con los datos del proyecto.
  final AutenticacionFirebase firebase;

  Sesion? _sesion;

  ControladorSesion({
    required this.api,
    required this.almacen,
    required this.repositorio,
    this.firebase = const AutenticacionFirebaseNula(),
  }) {
    api.alExpirarSesion = _olvidar;
  }

  /// Si la pantalla de ingreso debe ofrecer el botón de Firebase.
  bool get firebaseDisponible => firebase.disponible;

  Sesion? get sesion => _sesion;
  Perfil? get perfilActivo => _sesion?.perfilActivo;

  /// Recupera la sesión guardada y actualiza sus perfiles desde el servidor.
  ///
  /// Sin conexión se entra igual con lo guardado: el inventario vive también
  /// en el teléfono (offline-first). Solo un 401 obliga a ingresar de nuevo.
  Future<void> restaurar() async {
    final datos = await almacen.leer();
    if (datos == null) return;
    final Sesion guardada;
    try {
      guardada = Sesion.fromJson(datos);
    } catch (_) {
      // Lo guardado no tiene la forma que esta versión entiende: ocurre si el
      // formato cambió entre versiones de la app o si la escritura se cortó.
      // Se descarta y se pide ingresar otra vez, que es preferible a dejar la
      // app atascada en la pantalla de error reintentando leer lo mismo.
      await _olvidar();
      return;
    }
    api.token = guardada.token;
    try {
      final actual = await api.sesionActual();
      await _fijar(
        guardada.copiar(
          perfiles: actual.perfiles,
          perfilActivoId: guardada.perfilActivoId,
        ),
      );
    } on ApiException catch (e) {
      if (e.codigo == 401) {
        await _olvidar();
      } else {
        await _fijar(guardada);
      }
    }
  }

  Future<void> ingresar(String correo, String clave) async {
    final respuesta = await api.ingresar(correo, clave);
    await _abrir(respuesta);
  }

  Future<void> registrar({
    required String nombreFamilia,
    required String correo,
    required String clave,
    required String nombrePerfil,
  }) async {
    final respuesta = await api.registrar(
      nombreFamilia: nombreFamilia,
      correo: correo,
      clave: clave,
      nombrePerfil: nombrePerfil,
    );
    await _abrir(respuesta);
  }

  /// Entra con Firebase Authentication: Firebase comprueba la contraseña y devuelve un
  /// ID token; el servidor lo verifica y responde con una sesión normal de NoLoBotes.
  ///
  /// Dos credenciales distintas, una sola sesión: la contraseña de Firebase nunca llega
  /// al servidor NoLoBotes, y el token de sesión no sale de NoLoBotes.
  Future<void> entrarConFirebase(String correo, String clave) async {
    final idToken = await firebase.entrar(correo, clave);
    await _abrir(await api.ingresarConFirebase(idToken));
  }

  /// Crea la cuenta en Firebase y, con ella, la familia en el servidor.
  Future<void> crearCuentaConFirebase({
    required String correo,
    required String clave,
    String? nombreFamilia,
    String? nombrePerfil,
  }) async {
    final idToken = await firebase.crearCuenta(correo, clave);
    await _abrir(
      await api.ingresarConFirebase(
        idToken,
        nombreFamilia: nombreFamilia,
        nombrePerfil: nombrePerfil,
      ),
    );
  }

  Future<void> _abrir(Sesion respuesta) async {
    api.token = respuesta.token;
    repositorio.olvidar();
    await _fijar(respuesta);
  }

  Future<void> elegirPerfil(Perfil perfil) async {
    final actual = _sesion;
    if (actual != null) await _fijar(actual.copiar(perfilActivoId: perfil.id));
  }

  /// Vuelve al selector sin cerrar la cuenta.
  Future<void> cambiarPerfil() async {
    final actual = _sesion;
    if (actual != null) await _fijar(actual.copiar());
  }

  Future<void> agregarPerfil(String nombre) async {
    final nuevo = await api.crearPerfil(nombre);
    final actual = _sesion;
    if (actual == null) return;
    await _fijar(
      actual.copiar(
        perfiles: [...actual.perfiles, nuevo],
        perfilActivoId: actual.perfilActivoId,
      ),
    );
  }

  /// Sin conexión también se cierra en el teléfono. Antes se intenta subir lo
  /// pendiente; lo que no se pudo subir se pierde (la pantalla lo advierte).
  Future<void> cerrarSesion() async {
    try {
      await repositorio.sincronizar();
    } on Exception {
      // Se cierra igual.
    }
    try {
      await api.salir();
    } on ApiException {
      // El token vence solo en el servidor.
    }
    try {
      // Si entró por Firebase, también hay que cerrar esa sesión: si no, el próximo
      // ingreso la reutilizaría sin volver a pedir la contraseña.
      await firebase.salir();
    } on Exception {
      // Cerrar en el teléfono es lo que importa; Firebase caduca su token solo.
    }
    await repositorio.borrarLocal();
    await _olvidar();
  }

  Future<void> _fijar(Sesion sesion) async {
    _sesion = sesion;
    repositorio.perfilId = sesion.perfilActivo?.id;
    repositorio.perfilNombre = sesion.perfilActivo?.nombre;
    await repositorio.usarFamilia(sesion.familia.id);
    await almacen.guardar(sesion.toJson());
    notifyListeners();
  }

  Future<void> _olvidar() async {
    api.token = null;
    repositorio.olvidar();
    _sesion = null;
    await almacen.borrar();
    notifyListeners();
  }
}
