import 'package:shared_preferences/shared_preferences.dart';

import '../models/ajustes.dart';

/// Dónde se guardan los ajustes entre aperturas de la app.
/// Las pruebas usan [AlmacenAjustesMemoria].
abstract class AlmacenAjustes {
  Future<Ajustes> leer();
  Future<void> guardar(Ajustes ajustes);
}

/// Mismas claves que el DataStore de la app Kotlin, para que una familia que
/// use las dos apps encuentre la misma configuración.
class AlmacenAjustesPreferencias implements AlmacenAjustes {
  static const claveTema = 'dark_theme';
  static const claveOrden = 'inventory_sort';

  @override
  Future<Ajustes> leer() async {
    final preferencias = await SharedPreferences.getInstance();
    return Ajustes(
      temaOscuro: preferencias.getBool(claveTema) ?? false,
      orden: OrdenInventario.desdeClave(preferencias.getString(claveOrden)),
    );
  }

  @override
  Future<void> guardar(Ajustes ajustes) async {
    final preferencias = await SharedPreferences.getInstance();
    await preferencias.setBool(claveTema, ajustes.temaOscuro);
    await preferencias.setString(claveOrden, ajustes.orden.clave);
  }
}

/// Versión en memoria para las pruebas.
class AlmacenAjustesMemoria implements AlmacenAjustes {
  Ajustes valor;
  AlmacenAjustesMemoria([this.valor = const Ajustes()]);

  @override
  Future<Ajustes> leer() async => valor;

  @override
  Future<void> guardar(Ajustes ajustes) async {
    valor = ajustes;
  }
}
