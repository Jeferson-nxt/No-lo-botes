import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/alimento.dart';
import '../models/validacion.dart';
import '../servicios/almacen_local.dart';
import '../servicios/api_nolobotes.dart';
import '../servicios/fotos.dart';

/// Cómo está la copia del teléfono frente al servidor. La pantalla Inventario
/// la muestra en una franja para que la familia sepa si trabaja sin conexión.
@immutable
class EstadoSincronizacion {
  /// La última vez que se intentó, el servidor no respondió.
  final bool sinConexion;

  /// Cambios guardados en el teléfono que aún no llegan al servidor.
  final int pendientes;

  /// Motivo del último problema (sin conexión o un rechazo del servidor).
  final String? error;

  /// Última vez que el servidor respondió.
  final DateTime? ultima;

  const EstadoSincronizacion({
    this.sinConexion = false,
    this.pendientes = 0,
    this.error,
    this.ultima,
  });

  bool get alDia => !sinConexion && pendientes == 0 && error == null;
}

/// Datos de la pantalla Impacto. [guardado] indica que salen del teléfono
/// porque el servidor no respondió.
typedef DatosImpacto = ({
  ResumenImpacto resumen,
  List<ImpactoMensual> meses,
  List<Movimiento> movimientos,
  bool guardado,
});

/// Fachada que usan las pantallas. Es *offline-first*, como Room en la app
/// Kotlin: cada cambio se escribe primero en el teléfono ([local]) y después
/// se sube al servidor. Si no hay conexión, queda pendiente y se reintenta.
///
/// El inventario se publica como Stream para que la interfaz se reconstruya
/// con StreamBuilder; siempre sale de la copia del teléfono.
class RepositorioInventario {
  final ApiNoLoBotes api;

  /// Copia del inventario en el teléfono (SQLite en la app, memoria en pruebas).
  final AlmacenLocalInventario local;

  final _cambios = StreamController<List<Alimento>>.broadcast();
  List<Alimento>? _ultimo;

  /// Estado de la sincronización, para la franja de la pantalla Inventario.
  final estadoSync = ValueNotifier(const EstadoSincronizacion());

  /// Integrante activo: queda como autor de lo que se registra o retira.
  String? perfilId;

  /// Nombre del integrante activo, para mostrar sus retiros sin conexión.
  String? perfilNombre;

  /// Dónde viven las fotos de los alimentos (RF-41). Por defecto, el propio
  /// servidor NoLoBotes; las pruebas pueden poner otra en su lugar.
  final AlmacenFotos fotos;

  Future<void>? _sincronizando;
  bool _repetir = false;
  Timer? _reintentos;

  RepositorioInventario(
    this.api, {
    AlmacenFotos? fotos,
    AlmacenLocalInventario? local,
  }) : fotos = fotos ?? AlmacenFotosServidor(api),
       local = local ?? AlmacenLocalMemoria();

  /// Al cambiar de cuenta no debe verse el inventario de la familia anterior.
  /// Solo limpia la memoria: lo guardado en el teléfono se decide en
  /// [usarFamilia] y [borrarLocal].
  void olvidar() {
    _ultimo = null;
    perfilId = null;
    perfilNombre = null;
    estadoSync.value = const EstadoSincronizacion();
  }

  /// Se llama al abrir la sesión. Si lo guardado en el teléfono era de otra
  /// familia, se borra; si es de la misma, se conserva con sus pendientes.
  Future<void> usarFamilia(String id) async {
    final actual = await local.familia();
    if (actual == id) return;
    if (actual != null) await local.vaciar();
    await local.fijarFamilia(id);
  }

  /// Cerrar sesión: el teléfono queda sin los datos de la familia.
  Future<void> borrarLocal() async {
    await local.vaciar();
    olvidar();
  }

  /// Cambios que aún no llegan al servidor.
  int get pendientes => estadoSync.value.pendientes;

  /// Entrega primero la última lista conocida y luego cada cambio.
  Stream<List<Alimento>> get alimentos async* {
    final ultimo = _ultimo;
    if (ultimo != null) yield ultimo;
    yield* _cambios.stream;
  }

  Future<EstadoServidor> estado() => api.estado();

  /// Sin conexión, tiempo agotado o un servidor que no puede atender (5xx):
  /// el cambio se guarda y se vuelve a intentar más tarde.
  static bool esSinConexion(ApiException e) =>
      e.codigo == null || e.codigo! >= 500;

  /// Muestra lo guardado en el teléfono y luego sincroniza con el servidor.
  /// Nunca falla por falta de conexión: en ese caso la franja lo avisa.
  Future<void> cargar() async {
    if (_ultimo == null) await _publicarLocal();
    await sincronizar();
  }

  /// Sube lo pendiente y trae lo nuevo del servidor. Si ya hay una
  /// sincronización en curso, se espera a esa y se hace una vuelta más, para
  /// que el cambio recién guardado no quede fuera.
  Future<void> sincronizar() {
    final enCurso = _sincronizando;
    if (enCurso != null) {
      _repetir = true;
      return enCurso;
    }
    final tarea = _vueltas().whenComplete(() => _sincronizando = null);
    _sincronizando = tarea;
    return tarea;
  }

  Future<void> _vueltas() async {
    do {
      _repetir = false;
      await _unaVuelta();
    } while (_repetir);
  }

  Future<void> _unaVuelta() async {
    if (api.token == null) return;
    try {
      final rechazo = await _subirPendientes();
      await _mezclar(await api.alimentos());
      _fijarEstado(sinConexion: false, error: rechazo, ultima: DateTime.now());
    } on ApiException catch (e) {
      _fijarEstado(sinConexion: esSinConexion(e), error: e.mensaje);
    }
    await _publicarLocal();
  }

  void _fijarEstado({
    required bool sinConexion,
    String? error,
    DateTime? ultima,
  }) {
    final antes = estadoSync.value;
    estadoSync.value = EstadoSincronizacion(
      sinConexion: sinConexion,
      pendientes: antes.pendientes,
      error: error,
      ultima: ultima ?? antes.ultima,
    );
  }

  /// Publica en el Stream lo que hay en el teléfono, ordenado (RN-05).
  Future<void> _publicarLocal() async {
    final registros = await local.alimentos();
    final lista = [
      for (final r in registros)
        if (r.pendiente != Pendiente.eliminar && r.alimento.activo)
          r.alimento.copyWith(porSubir: r.pendiente != Pendiente.ninguno),
    ];
    // RN-05: lo que vence antes va primero.
    lista.sort((a, b) {
      final orden = a.fechaVencimiento.compareTo(b.fechaVencimiento);
      return orden != 0 ? orden : a.nombre.compareTo(b.nombre);
    });
    final movimientos = await local.movimientos();
    final antes = estadoSync.value;
    estadoSync.value = EstadoSincronizacion(
      sinConexion: antes.sinConexion,
      pendientes:
          registros.where((r) => r.pendiente != Pendiente.ninguno).length +
          movimientos.where((m) => m.pendiente).length,
      error: antes.error,
      ultima: antes.ultima,
    );
    _ultimo = lista;
    if (!_cambios.isClosed) _cambios.add(lista);
  }

  // ------------------------------------------------------- subir pendientes

  /// Sube altas y cambios, luego retiros (dependen de su alimento) y al final
  /// las eliminaciones. Lanza si no hay conexión; devuelve el último rechazo
  /// del servidor (un 400, por ejemplo) sin detener el resto.
  Future<String?> _subirPendientes() async {
    String? rechazo;

    for (final r in await local.alimentos()) {
      if (r.pendiente != Pendiente.crear &&
          r.pendiente != Pendiente.actualizar) {
        continue;
      }
      try {
        final guardado = await _subirAlimento(r);
        // Si se volvió a editar mientras subía, se conserva lo más nuevo.
        final ahora = await local.alimento(r.id);
        if (ahora != null && !_mismo(ahora.alimento, r.alimento)) continue;
        await local.cambiarAlimentos(guardar: [RegistroAlimento(guardado)]);
      } on ApiException catch (e) {
        if (esSinConexion(e) || e.codigo == 401) rethrow;
        rechazo = '«${r.alimento.nombre}»: ${e.mensaje}';
        await local.cambiarAlimentos(
          guardar: [
            RegistroAlimento(
              r.alimento,
              pendiente: r.pendiente,
              perfilId: r.perfilId,
              error: e.mensaje,
            ),
          ],
        );
      }
    }

    for (final m in await local.movimientos()) {
      if (!m.pendiente) continue;
      try {
        final guardado = await api.registrarMovimiento(m.movimiento);
        await local.cambiarMovimientos(guardar: [RegistroMovimiento(guardado)]);
      } on ApiException catch (e) {
        if (e.codigo == 409) {
          // Ya había llegado (se cortó la respuesta, no el envío).
          await local.cambiarMovimientos(
            guardar: [RegistroMovimiento(m.movimiento)],
          );
        } else if (esSinConexion(e) || e.codigo == 401) {
          rethrow;
        } else {
          rechazo = 'Retiro de «${m.movimiento.nombreAlimento}»: ${e.mensaje}';
        }
      }
    }

    for (final r in await local.alimentos()) {
      if (r.pendiente != Pendiente.eliminar) continue;
      try {
        await api.eliminar(r.id);
      } on ApiException catch (e) {
        if (esSinConexion(e) || e.codigo == 401) rethrow;
        // 404: ya no estaba. 409: tiene retiros y el servidor lo conserva;
        // al traer la lista vuelve a aparecer.
        if (e.codigo != 404) rechazo = '«${r.alimento.nombre}»: ${e.mensaje}';
      }
      await local.cambiarAlimentos(borrar: [r.id]);
    }
    return rechazo;
  }

  /// POST si nació en el teléfono y PUT si ya existía, como la app Kotlin:
  /// un 409 en el POST significa que ya llegó (se hace PUT) y un 404 en el
  /// PUT, que el servidor no lo tiene (se hace POST).
  Future<Alimento> _subirAlimento(RegistroAlimento r) async {
    if (r.pendiente == Pendiente.crear) {
      try {
        return await api.crear(r.alimento, perfilId: r.perfilId);
      } on ApiException catch (e) {
        if (e.codigo != 409) rethrow;
        return api.actualizar(r.alimento);
      }
    }
    try {
      return await api.actualizar(r.alimento);
    } on ApiException catch (e) {
      if (e.codigo != 404) rethrow;
      return api.crear(r.alimento, perfilId: r.perfilId);
    }
  }

  static bool _mismo(Alimento a, Alimento b) =>
      jsonEncode(a.toJson()) == jsonEncode(b.toJson());

  /// Reemplaza en el teléfono lo que llegó del servidor, sin pisar lo pendiente.
  Future<void> _mezclar(List<Alimento> delServidor) async {
    final locales = {for (final r in await local.alimentos()) r.id: r};
    final enServidor = {for (final a in delServidor) a.id};
    await local.cambiarAlimentos(
      borrar: [
        for (final r in locales.values)
          if (r.pendiente == Pendiente.ninguno && !enServidor.contains(r.id))
            r.id,
      ],
      guardar: [
        for (final a in delServidor)
          if ((locales[a.id]?.pendiente ?? Pendiente.ninguno) ==
              Pendiente.ninguno)
            RegistroAlimento(a),
      ],
    );
  }

  static const _seSubira = ' Se subirá al servidor cuando vuelva la conexión.';

  // ---------------------------------------------------------------- cambios

  /// Registra o edita: primero en el teléfono, luego POST (201) o PUT (200).
  ///
  /// [foto] sube una imagen nueva y [quitarFoto] borra la que hubiera. La foto
  /// necesita conexión y se envía **después** de que el alimento llegó al
  /// servidor, porque hasta ese momento el servidor no conoce su id.
  Future<String> guardar(
    Alimento alimento, {
    required bool nuevo,
    FotoElegida? foto,
    bool quitarFoto = false,
  }) async {
    final previo = await local.alimento(alimento.id);
    final completo = previo == null
        ? alimento
        : alimento.copyWith(
            registradoPor: previo.alimento.registradoPor,
            fotoActualizadaEn: previo.alimento.fotoActualizadaEn,
          );
    await local.cambiarAlimentos(
      guardar: [
        RegistroAlimento(
          completo.copyWith(porSubir: false),
          pendiente: nuevo || previo?.pendiente == Pendiente.crear
              ? Pendiente.crear
              : Pendiente.actualizar,
          perfilId: nuevo ? perfilId : previo?.perfilId,
        ),
      ],
    );
    await _publicarLocal();
    await sincronizar();

    final registro = await local.alimento(alimento.id);
    final subido = registro?.pendiente == Pendiente.ninguno;
    String aviso = '';
    if (foto != null || (quitarFoto && alimento.tieneFoto)) {
      if (!subido) {
        aviso =
            ' La foto necesita conexión: agrégala desde «Editar» cuando vuelva.';
      } else {
        // Si falla la foto, el alimento ya quedó guardado: se avisa sin perder
        // ese trabajo y sin hacer creer que no se registró nada.
        try {
          if (foto != null) {
            await fotos.guardar(alimento.id, foto);
          } else {
            await fotos.borrar(alimento.id);
          }
          await sincronizar();
        } on ApiException catch (e) {
          aviso = ' La foto no se pudo guardar: $e';
        }
      }
    }
    final nombre = '«${alimento.nombre}»';
    if (subido) {
      return (nuevo
              ? '$nombre se registró en el servidor.'
              : '$nombre se actualizó.') +
          aviso;
    }
    if (registro?.error != null) {
      return '$nombre quedó guardado en el teléfono, pero el servidor no lo '
          'aceptó: ${registro!.error}$aviso';
    }
    return (nuevo
            ? '$nombre se guardó en el teléfono.$_seSubira'
            : '$nombre se actualizó en el teléfono.$_seSubira') +
        aviso;
  }

  /// RN-07: lo que queda y el retiro, primero en el teléfono y luego PUT del
  /// alimento y POST del movimiento. Si se retira todo, el alimento queda
  /// inactivo con su cantidad original.
  Future<String> retirar(
    Alimento alimento,
    double cantidad,
    Destino destino,
  ) async {
    final queda = restante(alimento.cantidad, cantidad);
    final previo = await local.alimento(alimento.id);
    final actualizado = queda == 0
        ? alimento.copyWith(activo: false, porSubir: false)
        : alimento.copyWith(cantidad: queda, porSubir: false);
    final movimiento = Movimiento(
      id: generarId(),
      alimentoId: alimento.id,
      nombreAlimento: alimento.nombre,
      cantidad: cantidad,
      unidad: alimento.unidad,
      destino: destino,
      fecha: DateTime.now(),
      perfilId: perfilId,
      perfil: perfilNombre,
    );
    await local.cambiarAlimentos(
      guardar: [
        RegistroAlimento(
          actualizado,
          pendiente: previo?.pendiente == Pendiente.crear
              ? Pendiente.crear
              : Pendiente.actualizar,
          perfilId: previo?.perfilId,
        ),
      ],
    );
    await local.cambiarMovimientos(
      guardar: [RegistroMovimiento(movimiento, pendiente: true)],
    );
    await _publicarLocal();
    await sincronizar();

    final enServidor = !(await local.movimientos(
      alimentoId: alimento.id,
    )).any((m) => m.id == movimiento.id && m.pendiente);
    final pendiente = enServidor ? '' : _seSubira;
    return queda == 0
        ? '«${alimento.nombre}» salió del inventario (${destino.etiqueta}).$pendiente'
        : 'Quedan ${formatoCantidad(queda)} ${alimento.unidad} de «${alimento.nombre}».$pendiente';
  }

  /// RN-20: eliminar es solo para registros hechos por error.
  Future<String> eliminar(Alimento alimento) async {
    final sinRetiros = ApiException(
      '«${alimento.nombre}» tiene retiros registrados. Usa «Usar / retirar» '
      'para sacarlo: así su historial sigue contando en tu impacto.',
    );
    if ((await local.movimientos(alimentoId: alimento.id)).isNotEmpty) {
      throw sinRetiros;
    }
    final previo = await local.alimento(alimento.id);
    if (previo?.pendiente != Pendiente.crear) {
      try {
        if ((await api.movimientos(alimentoId: alimento.id)).isNotEmpty) {
          throw sinRetiros;
        }
      } on ApiException catch (e) {
        // Sin conexión basta con lo que sabe el teléfono; el servidor vuelve
        // a comprobarlo al borrar (409) y, si tenía retiros, lo conserva.
        if (identical(e, sinRetiros) || !esSinConexion(e)) rethrow;
      }
    }

    if (previo?.pendiente == Pendiente.crear) {
      // Nunca llegó al servidor: basta con quitarlo del teléfono.
      await local.cambiarAlimentos(borrar: [alimento.id]);
    } else {
      await local.cambiarAlimentos(
        guardar: [
          RegistroAlimento(
            alimento.copyWith(porSubir: false),
            pendiente: Pendiente.eliminar,
          ),
        ],
      );
    }
    await _publicarLocal();
    await sincronizar();
    return await local.alimento(alimento.id) == null
        ? '«${alimento.nombre}» se eliminó.'
        : '«${alimento.nombre}» se eliminó del teléfono. Se borrará del '
              'servidor cuando vuelva la conexión.';
  }

  /// GET /movimientos y GET /impacto. Sin conexión, se calcula con los
  /// retiros guardados en el teléfono.
  Future<DatosImpacto> impacto() async {
    try {
      final resultados = await Future.wait([api.movimientos(), api.impacto()]);
      final delServidor = resultados[0] as List<Movimiento>;
      final guardados = await local.movimientos();
      final enServidor = {for (final m in delServidor) m.id};
      await local.cambiarMovimientos(
        borrar: [
          for (final m in guardados)
            if (!m.pendiente && !enServidor.contains(m.id)) m.id,
        ],
        guardar: [for (final m in delServidor) RegistroMovimiento(m)],
      );
      final porSubir = [
        for (final m in guardados)
          if (m.pendiente && !enServidor.contains(m.id)) m.movimiento,
      ];
      final movimientos = [...porSubir, ...delServidor];
      return (
        resumen: ResumenImpacto.de(movimientos),
        meses: resultados[1] as List<ImpactoMensual>,
        movimientos: movimientos,
        guardado: false,
      );
    } on ApiException catch (e) {
      if (!esSinConexion(e)) rethrow;
      final movimientos = [
        for (final m in await local.movimientos()) m.movimiento,
      ]..sort((a, b) => b.fecha.compareTo(a.fecha));
      return (
        resumen: ResumenImpacto.de(movimientos),
        meses: impactoPorMes(movimientos),
        movimientos: movimientos,
        guardado: true,
      );
    }
  }

  /// Reintenta cada cierto tiempo mientras haya pendientes o falte conexión.
  /// Lo enciende `main`; las pruebas no lo usan para no dejar temporizadores.
  void iniciarReintentos([Duration cada = const Duration(seconds: 30)]) {
    _reintentos?.cancel();
    _reintentos = Timer.periodic(cada, (_) {
      final estado = estadoSync.value;
      if (_ultimo != null && (estado.pendientes > 0 || estado.sinConexion)) {
        sincronizar();
      }
    });
  }

  void cerrar() {
    _reintentos?.cancel();
    _cambios.close();
    estadoSync.dispose();
    api.cerrar();
  }
}

/// Lo mismo que la vista v_impacto_mensual del servidor, con los retiros del
/// teléfono: por mes (AAAA-MM), cuántos y qué porcentaje se aprovechó.
List<ImpactoMensual> impactoPorMes(List<Movimiento> movimientos) {
  final porMes = <String, List<Movimiento>>{};
  for (final m in movimientos) {
    final f = m.fecha.toLocal();
    final mes = '${f.year}-${f.month.toString().padLeft(2, '0')}';
    (porMes[mes] ??= []).add(m);
  }
  final meses = porMes.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final mes in meses)
      ImpactoMensual(
        mes,
        porMes[mes]!.length,
        (100 *
                porMes[mes]!.where((m) => m.destino.aprovechado).length /
                porMes[mes]!.length)
            .round(),
      ),
  ];
}
