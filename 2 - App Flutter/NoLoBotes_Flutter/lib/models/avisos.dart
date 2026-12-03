/// Avisos de vencimiento (PB-06). Misma regla RN-16 que la app Kotlin
/// (`domain/model/Alerts.kt`), para que las dos apps avisen lo mismo.
///
/// Regla pura: no toca Android ni el servidor, así que se prueba con
/// `flutter test` sin emulador.
library;

import 'alimento.dart';

/// Qué quiere que le avisen. Equivale a `AppSettings` de la app Kotlin.
class PreferenciasAviso {
  /// Avisa lo que vence hoy, mañana y en 2 días.
  final bool aviso48h;

  /// Avisa lo que vence hoy y mañana.
  final bool aviso24h;

  const PreferenciasAviso({this.aviso48h = false, this.aviso24h = false});

  /// Ningún aviso activo: no se notifica nada, ni siquiera lo vencido.
  bool get activo => aviso48h || aviso24h;

  /// Hasta cuántos días hacia adelante se avisa. -1 cuando no hay avisos.
  ///
  /// 48 h manda sobre 24 h: si las dos están activas, el horizonte es 2.
  int get horizonte => aviso48h ? 2 : (aviso24h ? 1 : -1);

  PreferenciasAviso copyWith({bool? aviso48h, bool? aviso24h}) =>
      PreferenciasAviso(
        aviso48h: aviso48h ?? this.aviso48h,
        aviso24h: aviso24h ?? this.aviso24h,
      );

  @override
  bool operator ==(Object other) =>
      other is PreferenciasAviso &&
      other.aviso48h == aviso48h &&
      other.aviso24h == aviso24h;

  @override
  int get hashCode => Object.hash(aviso48h, aviso24h);
}

/// Lo que hay que avisar hoy, ya separado por cuándo vence.
class ResumenAviso {
  final List<Alimento> vencidos;
  final List<Alimento> hoy;
  final List<Alimento> manana;
  final List<Alimento> enDosDias;

  const ResumenAviso({
    this.vencidos = const [],
    this.hoy = const [],
    this.manana = const [],
    this.enDosDias = const [],
  });

  /// Lo que todavía no vence, en orden de urgencia.
  List<Alimento> get porVencer => [...hoy, ...manana, ...enDosDias];

  bool get vacio => vencidos.isEmpty && porVencer.isEmpty;

  /// Cuántos entran en el aviso, contando los ya vencidos.
  int get total => vencidos.length + porVencer.length;
}

/// Decide qué avisar. Igual que `ExpirationAlertPolicy.digest`.
abstract final class PoliticaAvisos {
  static ResumenAviso resumen(
    List<Alimento> alimentos,
    DateTime hoy,
    PreferenciasAviso preferencias,
  ) {
    final dia = soloFecha(hoy);
    final horizonte = preferencias.horizonte;

    final activos = alimentos.where((a) => a.activo).toList()
      ..sort((a, b) => a.fechaVencimiento.compareTo(b.fechaVencimiento));

    List<Alimento> enDias(int dias) {
      if (dias > horizonte) return const [];
      final objetivo = dia.add(Duration(days: dias));
      return activos
          .where((a) => soloFecha(a.fechaVencimiento) == objetivo)
          .toList();
    }

    return ResumenAviso(
      // Lo vencido solo se incluye si hay algún aviso activo.
      vencidos: horizonte < 0
          ? const []
          : activos
                .where((a) => soloFecha(a.fechaVencimiento).isBefore(dia))
                .toList(),
      hoy: enDias(0),
      manana: enDias(1),
      enDosDias: enDias(2),
    );
  }
}

/// Un aviso ya colocado en un día concreto, listo para programar.
class AvisoProgramado {
  /// Día en que debe sonar, a la hora de [PlanificadorAvisos.hora].
  final DateTime fecha;
  final TextoAviso texto;
  const AvisoProgramado(this.fecha, this.texto);

  @override
  String toString() => '${fechaTexto(fecha)} → $texto';
}

/// Convierte el inventario en los avisos de los próximos días.
///
/// La app Kotlin recalcula el aviso cada mañana con WorkManager. Flutter no
/// tiene un trabajo en segundo plano equivalente sin sumar otro plugin, así
/// que aquí se adelanta el cálculo: se simula cada día del horizonte y se deja
/// programada la notificación que correspondería a ese día. El resultado que
/// ve la familia es el mismo, y se vuelve a planificar cada vez que cambia el
/// inventario, así que nunca queda un texto viejo.
abstract final class PlanificadorAvisos {
  /// Hora del aviso, igual que la app Kotlin.
  static const hora = 9;

  /// Cuántos días hacia adelante se dejan programados.
  static const diasPlanificados = 14;

  static List<AvisoProgramado> planificar(
    List<Alimento> alimentos,
    DateTime desde,
    PreferenciasAviso preferencias, {
    int dias = diasPlanificados,
  }) {
    if (!preferencias.activo) return const [];

    final hoy = soloFecha(desde);
    final planes = <AvisoProgramado>[];

    for (var i = 0; i < dias; i++) {
      final dia = hoy.add(Duration(days: i));
      // El aviso de hoy ya pasó si son más de las 9:00.
      if (i == 0 && desde.hour >= hora) continue;

      final texto = MensajeAviso.construir(
        PoliticaAvisos.resumen(alimentos, dia, preferencias),
        manual: false,
      );
      if (texto != null) {
        planes.add(
          AvisoProgramado(DateTime(dia.year, dia.month, dia.day, hora), texto),
        );
      }
    }
    return planes;
  }
}

/// Título y líneas de la notificación.
class TextoAviso {
  final String titulo;
  final List<String> lineas;
  const TextoAviso(this.titulo, this.lineas);

  /// Cuerpo en una sola línea, como lo muestra la notificación contraída.
  String get cuerpo => lineas.join(' · ');

  @override
  String toString() => '$titulo — $cuerpo';
}

/// Arma el texto del aviso. Igual que `AlertMessage.build`.
abstract final class MensajeAviso {
  /// Devuelve `null` cuando no hay nada que avisar y el chequeo es automático,
  /// para no molestar a diario sin motivo. Con `manual: true` (el botón
  /// «Probar aviso ahora») siempre responde algo.
  static TextoAviso? construir(ResumenAviso resumen, {required bool manual}) {
    if (resumen.vacio) {
      return manual
          ? const TextoAviso('Todo en orden', [
              'Ningún alimento vence en las próximas 48 horas.',
            ])
          : null;
    }

    String nombres(List<Alimento> lista) =>
        lista.map((a) => a.nombre).join(', ');

    final lineas = <String>[
      if (resumen.hoy.isNotEmpty) 'Hoy: ${nombres(resumen.hoy)}',
      if (resumen.manana.isNotEmpty) 'Mañana: ${nombres(resumen.manana)}',
      if (resumen.enDosDias.isNotEmpty)
        'En 2 días: ${nombres(resumen.enDosDias)}',
      if (resumen.vencidos.isNotEmpty)
        'Ya vencidos, revísalos: ${nombres(resumen.vencidos)}',
    ];

    final cuantos = resumen.porVencer.length;
    final titulo = switch (cuantos) {
      0 =>
        resumen.vencidos.length == 1
            ? '1 alimento con fecha vencida'
            : '${resumen.vencidos.length} alimentos con fecha vencida',
      1 => '1 alimento por vencer',
      _ => '$cuantos alimentos por vencer',
    };

    return TextoAviso(titulo, lineas);
  }
}
