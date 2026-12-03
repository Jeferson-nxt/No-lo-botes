import 'package:shared_preferences/shared_preferences.dart';

import '../models/avisos.dart';

/// Dónde se guardan las preferencias de aviso entre aperturas de la app.
/// Las pruebas usan [AlmacenAvisosMemoria].
abstract class AlmacenAvisos {
  Future<PreferenciasAviso> leer();
  Future<void> guardar(PreferenciasAviso preferencias);
}

/// Mismas claves que el DataStore de la app Kotlin, para que una familia que
/// use las dos apps encuentre la misma configuración descrita en el informe.
class AlmacenAvisosPreferencias implements AlmacenAvisos {
  static const clave48h = 'alert_48h';
  static const clave24h = 'alert_24h';

  @override
  Future<PreferenciasAviso> leer() async {
    final preferencias = await SharedPreferences.getInstance();
    return PreferenciasAviso(
      aviso48h: preferencias.getBool(clave48h) ?? false,
      aviso24h: preferencias.getBool(clave24h) ?? false,
    );
  }

  @override
  Future<void> guardar(PreferenciasAviso preferencias) async {
    final almacen = await SharedPreferences.getInstance();
    await almacen.setBool(clave48h, preferencias.aviso48h);
    await almacen.setBool(clave24h, preferencias.aviso24h);
  }
}

/// Versión en memoria para las pruebas.
class AlmacenAvisosMemoria implements AlmacenAvisos {
  PreferenciasAviso valor;
  AlmacenAvisosMemoria([this.valor = const PreferenciasAviso()]);

  @override
  Future<PreferenciasAviso> leer() async => valor;

  @override
  Future<void> guardar(PreferenciasAviso preferencias) async {
    valor = preferencias;
  }
}
