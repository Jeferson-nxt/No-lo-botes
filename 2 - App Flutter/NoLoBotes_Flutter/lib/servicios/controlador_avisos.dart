import 'package:flutter/foundation.dart';

import '../models/alimento.dart';
import '../models/avisos.dart';
import 'notificador_avisos.dart';
import 'preferencias_avisos.dart';

/// Estado de los recordatorios de vencimiento: qué pidió la familia, si el
/// sistema dio permiso y cuántos avisos quedaron programados.
///
/// Equivale a la parte de `SettingsViewModel` que maneja los avisos en la app
/// Kotlin. Avisa a la interfaz con [ChangeNotifier], igual que la sesión.
class ControladorAvisos extends ChangeNotifier {
  final AlmacenAvisos almacen;
  final Notificador notificador;

  ControladorAvisos({required this.almacen, required this.notificador});

  PreferenciasAviso _preferencias = const PreferenciasAviso();
  PreferenciasAviso get preferencias => _preferencias;

  bool _cargado = false;
  bool get cargado => _cargado;

  bool _permiso = true;

  /// Falso cuando los avisos están encendidos pero Android no los permite.
  bool get permisoConcedido => _permiso;

  int _programados = 0;
  int get programados => _programados;

  /// Último inventario conocido, para reprogramar al cambiar un interruptor
  /// sin tener que volver a pedirlo al servidor.
  List<Alimento> _ultimoInventario = const [];

  /// Lee lo guardado y el estado del permiso. Se llama al abrir Ajustes.
  Future<void> cargar() async {
    _preferencias = await almacen.leer();
    _permiso = await notificador.permisoConcedido();
    _cargado = true;
    notifyListeners();
  }

  /// Enciende o apaga un aviso y vuelve a programar.
  ///
  /// 48 h incluye lo de 24 h, así que encender 48 h enciende las dos y apagar
  /// 24 h apaga las dos: la regla RN-16 no admite «solo el tercer día».
  Future<void> cambiar({bool? aviso48h, bool? aviso24h}) async {
    var nuevas = _preferencias;
    if (aviso48h != null) {
      nuevas = nuevas.copyWith(
        aviso48h: aviso48h,
        aviso24h: aviso48h ? true : nuevas.aviso24h,
      );
    }
    if (aviso24h != null) {
      nuevas = nuevas.copyWith(
        aviso24h: aviso24h,
        aviso48h: aviso24h ? nuevas.aviso48h : false,
      );
    }
    if (nuevas == _preferencias) return;

    // Al encender por primera vez hay que pedir el permiso de Android 13+.
    if (nuevas.activo && !_permiso) {
      _permiso = await notificador.pedirPermiso();
      if (!_permiso) {
        // Sin permiso el interruptor queda apagado, con la explicación en
        // pantalla: prometer un aviso que no va a llegar sería peor.
        notifyListeners();
        return;
      }
    }

    _preferencias = nuevas;
    await almacen.guardar(nuevas);
    await _reprogramar();
  }

  /// El usuario concede el permiso desde el aviso de Ajustes.
  Future<void> pedirPermiso() async {
    _permiso = await notificador.pedirPermiso();
    if (_permiso) {
      await _reprogramar();
    } else {
      notifyListeners();
    }
  }

  /// Vuelve a programar con el inventario recién cargado. La llama el
  /// inventario cada vez que recibe una lista nueva del servidor.
  Future<void> sincronizar(List<Alimento> alimentos) async {
    _ultimoInventario = alimentos;
    if (!_cargado) await cargar();
    await _reprogramar();
  }

  Future<void> _reprogramar() async {
    _programados = await notificador.reprogramar(
      _ultimoInventario,
      _preferencias,
    );
    notifyListeners();
  }

  /// «Probar aviso ahora»: muestra el aviso que tocaría hoy, o «Todo en orden».
  Future<TextoAviso> probarAhora() async {
    final texto = MensajeAviso.construir(
      PoliticaAvisos.resumen(
        _ultimoInventario,
        DateTime.now(),
        // Con los avisos apagados igual se muestra qué vence en 48 h, para que
        // la prueba sirva de vista previa antes de encenderlos.
        _preferencias.activo
            ? _preferencias
            : const PreferenciasAviso(aviso48h: true, aviso24h: true),
      ),
      manual: true,
    )!;
    await notificador.mostrarAhora(texto);
    return texto;
  }

  /// Resumen de lo que avisaría hoy, para mostrarlo dentro de la app.
  ResumenAviso get resumenDeHoy => PoliticaAvisos.resumen(
    _ultimoInventario,
    DateTime.now(),
    _preferencias.activo
        ? _preferencias
        : const PreferenciasAviso(aviso48h: true, aviso24h: true),
  );
}
