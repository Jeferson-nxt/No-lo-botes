import 'package:firebase_auth/firebase_auth.dart';

/// Error de Firebase ya traducido a algo que la familia pueda leer.
class ErrorAutenticacion implements Exception {
  final String mensaje;
  const ErrorAutenticacion(this.mensaje);

  @override
  String toString() => mensaje;
}

/// Lo que la app necesita de Firebase Authentication: entrar, crear la cuenta y
/// conseguir el ID token que el servidor va a verificar.
///
/// Es una interfaz para que las pruebas no necesiten un proyecto de Firebase ni red,
/// igual que `Notificador` en los avisos.
abstract class AutenticacionFirebase {
  /// Falso cuando el proyecto no está configurado: la pantalla esconde el botón.
  bool get disponible;

  /// Entra con un correo y una contraseña de Firebase y devuelve su ID token.
  Future<String> entrar(String correo, String clave);

  /// Crea la cuenta en Firebase y devuelve su ID token.
  Future<String> crearCuenta(String correo, String clave);

  /// Cierra la sesión de Firebase. La del servidor NoLoBotes se cierra aparte.
  Future<void> salir();
}

/// Sin Firebase configurado. No falla al construirse: simplemente no está disponible,
/// así la app entera sigue funcionando con el ingreso propio del servidor.
class AutenticacionFirebaseNula implements AutenticacionFirebase {
  const AutenticacionFirebaseNula();

  @override
  bool get disponible => false;

  @override
  Future<String> entrar(String correo, String clave) =>
      throw const ErrorAutenticacion('Firebase no está configurado en esta app.');

  @override
  Future<String> crearCuenta(String correo, String clave) =>
      throw const ErrorAutenticacion('Firebase no está configurado en esta app.');

  @override
  Future<void> salir() async {}
}

/// Firebase Authentication de verdad.
class AutenticacionFirebaseReal implements AutenticacionFirebase {
  final FirebaseAuth _auth;

  AutenticacionFirebaseReal({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  @override
  bool get disponible => true;

  @override
  Future<String> entrar(String correo, String clave) => _conToken(
    () => _auth.signInWithEmailAndPassword(email: correo, password: clave),
  );

  @override
  Future<String> crearCuenta(String correo, String clave) => _conToken(
    () => _auth.createUserWithEmailAndPassword(email: correo, password: clave),
  );

  @override
  Future<void> salir() => _auth.signOut();

  /// El ID token es lo único que viaja al servidor: la contraseña se queda en Firebase.
  Future<String> _conToken(Future<UserCredential> Function() accion) async {
    final UserCredential credencial;
    try {
      credencial = await accion();
    } on FirebaseAuthException catch (e) {
      throw ErrorAutenticacion(_mensaje(e));
    }
    final token = await credencial.user?.getIdToken();
    if (token == null || token.isEmpty) {
      throw const ErrorAutenticacion(
        'Firebase no devolvió la credencial de la sesión.',
      );
    }
    return token;
  }

  /// Los códigos de Firebase vienen en inglés; la app habla en español.
  static String _mensaje(FirebaseAuthException e) => switch (e.code) {
    'invalid-credential' ||
    'invalid-email' ||
    'wrong-password' ||
    'user-not-found' => 'Correo o contraseña incorrectos en Firebase.',
    'email-already-in-use' =>
      'Ese correo ya tiene cuenta en Firebase. Usa «Entrar con Firebase».',
    'weak-password' => 'La contraseña de Firebase debe tener al menos 6 caracteres.',
    'user-disabled' => 'Esa cuenta de Firebase está deshabilitada.',
    'too-many-requests' =>
      'Demasiados intentos. Espera un momento antes de volver a probar.',
    'network-request-failed' => 'No se pudo conectar con Firebase. Revisa tu conexión.',
    'operation-not-allowed' =>
      'El proyecto de Firebase no tiene habilitado el ingreso con correo y contraseña.',
    _ => e.message ?? 'No se pudo entrar con Firebase (${e.code}).',
  };
}
