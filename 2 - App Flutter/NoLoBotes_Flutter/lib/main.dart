import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/nolobotes_app.dart';
import 'firebase/opciones_firebase.dart';
import 'repositories/inventario.dart';
import 'repositories/recetas.dart';
import 'servicios/almacen_local.dart';
import 'servicios/almacen_sesion.dart';
import 'servicios/api_nolobotes.dart';
import 'servicios/api_recetas.dart';
import 'servicios/autenticacion_firebase.dart';
import 'servicios/cache_recetas.dart';
import 'servicios/controlador_ajustes.dart';
import 'servicios/controlador_avisos.dart';
import 'servicios/controlador_sesion.dart';
import 'servicios/fotos.dart';
import 'servicios/notificador_avisos.dart';
import 'servicios/preferencias_ajustes.dart';
import 'servicios/preferencias_avisos.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = ApiNoLoBotes();
  // Offline-first: el inventario se guarda en SQLite y se sincroniza con el
  // servidor; mientras haya pendientes o falte conexión, se reintenta solo.
  final repositorio = RepositorioInventario(api, local: AlmacenLocalSqlite())
    ..iniciarReintentos();
  final firebase = await iniciarFirebase();
  // El tema se lee antes de pintar: así nadie ve la app en claro un instante
  // para que cambie a oscuro al siguiente frame.
  final ajustes = ControladorAjustes(almacen: AlmacenAjustesPreferencias());
  await ajustes.cargar();
  runApp(
    NoLoBotesApp(
      repositorio: repositorio,
      sesion: ControladorSesion(
        api: api,
        almacen: AlmacenPreferencias(),
        repositorio: repositorio,
        firebase: firebase,
      ),
      avisos: ControladorAvisos(
        almacen: AlmacenAvisosPreferencias(),
        notificador: NotificadorAvisos(),
      ),
      recetas: RepositorioRecetas(
        ApiRecetas(),
        almacen: AlmacenRecetasPreferencias(),
      ),
      ajustes: ajustes,
      selectorDeFotos: SelectorImagePicker(),
    ),
  );
}

/// Arranca Firebase solo si la app se compiló con los datos del proyecto
/// (ver [OpcionesFirebase]). Si faltan, o si Firebase no arranca, la app abre igual
/// y se entra con el ingreso propio del servidor: Firebase es una segunda forma de
/// entrar, no un requisito para usar NoLoBotes.
Future<AutenticacionFirebase> iniciarFirebase() async {
  if (!OpcionesFirebase.estaConfigurado) {
    debugPrint(
      'Firebase sin configurar (falta ${OpcionesFirebase.faltantes.join(', ')}). '
      'La app usa el ingreso propio del servidor.',
    );
    return const AutenticacionFirebaseNula();
  }
  try {
    await Firebase.initializeApp(options: OpcionesFirebase.opciones);
    return AutenticacionFirebaseReal();
  } catch (e) {
    debugPrint('Firebase no se pudo iniciar: $e');
    return const AutenticacionFirebaseNula();
  }
}
