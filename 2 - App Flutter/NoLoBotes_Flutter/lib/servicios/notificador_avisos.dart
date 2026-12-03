import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as datos_zonas;
import 'package:timezone/timezone.dart' as tz;

import '../models/alimento.dart';
import '../models/avisos.dart';

/// Lo que la aplicación necesita de las notificaciones del sistema.
///
/// Se declara aparte para que las pruebas de widgets usen [NotificadorNulo] y
/// no dependan del plugin de Android.
abstract class Notificador {
  Future<bool> pedirPermiso();
  Future<bool> permisoConcedido();
  Future<void> mostrarAhora(TextoAviso texto);
  Future<int> reprogramar(
    List<Alimento> alimentos,
    PreferenciasAviso preferencias, {
    DateTime? ahora,
  });
  Future<void> cancelarTodos();
}

/// No hace nada. Para las pruebas y para las plataformas sin notificaciones.
class NotificadorNulo implements Notificador {
  const NotificadorNulo();

  @override
  Future<bool> pedirPermiso() async => true;

  @override
  Future<bool> permisoConcedido() async => true;

  @override
  Future<void> mostrarAhora(TextoAviso texto) async {}

  @override
  Future<int> reprogramar(
    List<Alimento> alimentos,
    PreferenciasAviso preferencias, {
    DateTime? ahora,
  }) async => PlanificadorAvisos.planificar(
    alimentos,
    ahora ?? DateTime.now(),
    preferencias,
  ).length;

  @override
  Future<void> cancelarTodos() async {}
}

/// Muestra y programa los avisos de vencimiento en el teléfono.
///
/// Equivale a `AlertNotifier` + `WorkManagerAlertScheduler` de la app Kotlin.
/// La regla de qué avisar no vive aquí, sino en [PoliticaAvisos], para poder
/// probarla sin Android.
class NotificadorAvisos implements Notificador {
  /// Canal de Android. Mismo nombre visible que en la app Kotlin.
  static const idCanal = 'alimentos_por_vencer';
  static const nombreCanal = 'Alimentos por vencer';

  /// Rango de ids reservado para los avisos diarios programados.
  static const primerIdDiario = 2000;

  /// Id del aviso inmediato de «Probar aviso ahora».
  static const idPrueba = 1999;

  /// Perú no aplica horario de verano, así que la hora programada no se corre.
  static const zonaHoraria = 'America/Lima';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _listo = false;

  NotificadorAvisos([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Prepara el plugin y las zonas horarias. Se puede llamar varias veces.
  Future<void> iniciar() async {
    if (_listo) return;
    datos_zonas.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation(zonaHoraria));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _listo = true;
  }

  /// Android 13+ exige permiso para notificar. Devuelve si quedó concedido.
  @override
  Future<bool> pedirPermiso() async {
    await iniciar();
    return await _android?.requestNotificationsPermission() ?? true;
  }

  @override
  Future<bool> permisoConcedido() async {
    await iniciar();
    return await _android?.areNotificationsEnabled() ?? true;
  }

  NotificationDetails _detalles(TextoAviso texto) => NotificationDetails(
    android: AndroidNotificationDetails(
      idCanal,
      nombreCanal,
      channelDescription:
          'Aviso diario de los alimentos que están por vencer o ya vencieron.',
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(
        texto.lineas.join('\n'),
        contentTitle: texto.titulo,
      ),
    ),
  );

  /// Muestra un aviso ahora mismo. Lo usa «Probar aviso ahora».
  @override
  Future<void> mostrarAhora(TextoAviso texto) async {
    await iniciar();
    await _plugin.show(
      id: idPrueba,
      title: texto.titulo,
      body: texto.cuerpo,
      notificationDetails: _detalles(texto),
    );
  }

  /// Rehace la programación completa a partir del inventario.
  ///
  /// Borra los avisos pendientes y vuelve a dejar uno por cada día del
  /// horizonte que tenga algo que decir. Se llama al abrir el inventario y
  /// cada vez que cambia, así que el texto nunca queda desactualizado.
  ///
  /// Devuelve cuántos avisos quedaron programados.
  @override
  Future<int> reprogramar(
    List<Alimento> alimentos,
    PreferenciasAviso preferencias, {
    DateTime? ahora,
  }) async {
    await iniciar();
    await cancelarTodos();
    if (!preferencias.activo) return 0;
    if (!await permisoConcedido()) return 0;

    final planes = PlanificadorAvisos.planificar(
      alimentos,
      ahora ?? DateTime.now(),
      preferencias,
    );

    // Sin permiso de alarma exacta, Android agrupa el aviso con otros; para
    // un recordatorio diario eso es aceptable y evita pedir un permiso más.
    final exactas = await _android?.canScheduleExactNotifications() ?? false;
    final modo = exactas
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    var programados = 0;
    for (var i = 0; i < planes.length; i++) {
      final plan = planes[i];
      try {
        await _plugin.zonedSchedule(
          id: primerIdDiario + i,
          scheduledDate: tz.TZDateTime.from(plan.fecha, tz.local),
          title: plan.texto.titulo,
          body: plan.texto.cuerpo,
          notificationDetails: _detalles(plan.texto),
          androidScheduleMode: modo,
        );
        programados++;
      } on Exception catch (e) {
        // Un aviso que no se pudo programar no debe tumbar la app ni impedir
        // los demás: el inventario sigue funcionando sin recordatorios.
        debugPrint(
          'NoLoBotes: no se pudo programar el aviso de '
          '${fechaTexto(plan.fecha)}: $e',
        );
      }
    }
    return programados;
  }

  /// Quita todos los avisos pendientes. Se usa al apagar los recordatorios.
  @override
  Future<void> cancelarTodos() async {
    await iniciar();
    for (var i = 0; i < PlanificadorAvisos.diasPlanificados; i++) {
      await _plugin.cancel(id: primerIdDiario + i);
    }
  }
}
