// Inventario guardado en el teléfono (offline-first), como Room en la app Kotlin:
// cada cambio se escribe primero en el teléfono y después se sube al servidor.
import 'package:flutter_test/flutter_test.dart';
import 'package:nolobotes/models/alimento.dart';
import 'package:nolobotes/repositories/inventario.dart';
import 'package:nolobotes/servicios/almacen_local.dart';
import 'package:nolobotes/servicios/api_nolobotes.dart';
import 'package:nolobotes/servicios/controlador_sesion.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'servidor_simulado.dart';

Alimento _leche({String id = 'l1', double cantidad = 2}) => Alimento(
  id: id,
  categoriaId: 3,
  nombre: 'Leche',
  cantidad: cantidad,
  unidad: 'L',
  ubicacion: 'Refrigerador',
  fechaIngreso: DateTime(2026, 12, 1),
  fechaVencimiento: DateTime(2026, 12, 9),
);

void main() {
  late ServidorSimulado servidor;
  late AlmacenLocalMemoria local;
  late RepositorioInventario repo;

  setUp(() {
    servidor = ServidorSimulado();
    local = AlmacenLocalMemoria();
    repo = servidor.repositorio(local: local)..perfilId = 'p1';
  });

  group('sin conexión', () {
    test('registrar guarda en el teléfono y sube al volver', () async {
      servidor.apagado = true;
      final mensaje = await repo.guardar(_leche(), nuevo: true);
      expect(mensaje, contains('se guardó en el teléfono'));
      expect((await local.alimento('l1'))!.pendiente, Pendiente.crear);
      expect(repo.estadoSync.value.sinConexion, isTrue);
      expect(repo.pendientes, 1);

      servidor.apagado = false;
      await repo.sincronizar();
      expect(servidor.alimentos.single['id'], 'l1');
      expect(servidor.alimentos.single['registradoPor'], 'Ana');
      expect((await local.alimento('l1'))!.pendiente, Pendiente.ninguno);
      expect(repo.estadoSync.value.alDia, isTrue);
    });

    test('el inventario se lee del teléfono aunque el servidor no responda', () async {
      servidor.alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05'));
      await repo.cargar();
      servidor.apagado = true;

      final otro = servidor.repositorio(local: local);
      await otro.cargar();
      expect((await otro.alimentos.first).map((a) => a.nombre), ['Pan']);
      expect(otro.estadoSync.value.sinConexion, isTrue);
    });

    test('retirar sin conexión: al volver, PUT del alimento y luego POST del retiro', () async {
      servidor.alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05', cantidad: 3));
      await repo.cargar();
      servidor.apagado = true;
      final pan = (await local.alimento('a1'))!.alimento;

      final mensaje = await repo.retirar(pan, 1, Destino.consumido);
      expect(mensaje, startsWith('Quedan 2 kg de «Pan».'));
      expect(mensaje, contains('cuando vuelva la conexión'));
      expect(repo.pendientes, 2, reason: 'el cambio del alimento y el retiro');

      servidor
        ..apagado = false
        ..solicitudes.clear();
      await repo.sincronizar();
      final put = servidor.solicitudes.indexOf('PUT /api/alimentos/a1');
      final post = servidor.solicitudes.indexOf('POST /api/movimientos');
      expect(put, greaterThanOrEqualTo(0));
      expect(post, greaterThan(put));
      expect(servidor.alimentos.single['cantidad'], 2);
      expect(servidor.movimientos.single['perfilId'], 'p1');
      expect(repo.pendientes, 0);
    });

    test('eliminar algo que nunca llegó al servidor no le pide nada', () async {
      servidor.apagado = true;
      await repo.guardar(_leche(), nuevo: true);
      final mensaje = await repo.eliminar(_leche());
      expect(mensaje, '«Leche» se eliminó.');
      expect(await local.alimentos(), isEmpty);

      servidor
        ..apagado = false
        ..solicitudes.clear();
      await repo.sincronizar();
      expect(servidor.solicitudes, isNot(contains('DELETE /api/alimentos/l1')));
      expect(servidor.alimentos, isEmpty);
    });

    test('eliminar sin conexión: DELETE al volver', () async {
      servidor.alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05'));
      await repo.cargar();
      servidor.apagado = true;
      final pan = (await local.alimento('a1'))!.alimento;
      expect(await repo.eliminar(pan), contains('se eliminó del teléfono'));
      expect(await repo.alimentos.first, isEmpty);

      servidor.apagado = false;
      await repo.sincronizar();
      expect(servidor.alimentos, isEmpty);
      expect(await local.alimentos(), isEmpty);
    });

    test('no deja eliminar si en el teléfono hay retiros del alimento', () async {
      servidor.alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05', cantidad: 3));
      await repo.cargar();
      servidor.apagado = true;
      final pan = (await local.alimento('a1'))!.alimento;
      await repo.retirar(pan, 1, Destino.consumido);
      expect(
        () => repo.eliminar(pan),
        throwsA(isA<ApiException>().having((e) => e.mensaje, 'mensaje', contains('tiene retiros'))),
      );
    });

    test('Impacto se calcula con los retiros del teléfono', () async {
      servidor.alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05', cantidad: 3));
      await repo.cargar();
      servidor.apagado = true;
      final pan = (await local.alimento('a1'))!.alimento;
      await repo.retirar(pan, 1, Destino.consumido);
      await repo.retirar(pan.copyWith(cantidad: 2), 2, Destino.desperdiciado);

      final datos = await repo.impacto();
      expect(datos.guardado, isTrue);
      expect(datos.resumen.total, 2);
      expect(datos.resumen.porcentajeAprovechado, 50);
      expect(datos.meses.single.retiros, 2);
    });
  });

  group('conflictos (como la app Kotlin)', () {
    test('POST con 409: el alimento ya estaba, se hace PUT', () async {
      // Se cortó la respuesta del primer POST: el servidor sí lo guardó.
      servidor.alimentos.add({
        ..._leche().toJson(),
        'registradoPor': 'Ana',
      });
      await local.cambiarAlimentos(
        guardar: [RegistroAlimento(_leche(cantidad: 5), pendiente: Pendiente.crear)],
      );
      await repo.sincronizar();
      expect(servidor.solicitudes, containsAllInOrder(['POST /api/alimentos', 'PUT /api/alimentos/l1']));
      expect(servidor.alimentos.single['cantidad'], 5);
      expect((await local.alimento('l1'))!.pendiente, Pendiente.ninguno);
    });

    test('PUT con 404: el servidor lo perdió, se hace POST', () async {
      await local.cambiarAlimentos(
        guardar: [RegistroAlimento(_leche(), pendiente: Pendiente.actualizar)],
      );
      await repo.sincronizar();
      expect(servidor.solicitudes, containsAllInOrder(['PUT /api/alimentos/l1', 'POST /api/alimentos']));
      expect(servidor.alimentos.single['id'], 'l1');
    });

    test('traer del servidor no pisa un cambio que aún no se sube', () async {
      servidor.alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05', cantidad: 3));
      await repo.cargar();
      servidor.apagado = true;
      final pan = (await local.alimento('a1'))!.alimento;
      await repo.guardar(pan.copyWith(cantidad: 7), nuevo: false);
      // Mientras tanto, otro integrante lo cambió en el servidor.
      servidor.alimentos.single['cantidad'] = 9;

      servidor.apagado = false;
      await repo.sincronizar();
      expect(servidor.alimentos.single['cantidad'], 7, reason: 'gana el último cambio guardado');
      expect((await local.alimento('a1'))!.alimento.cantidad, 7);
    });

    test('un rechazo del servidor (400) no detiene lo demás y se informa', () async {
      await local.cambiarAlimentos(
        guardar: [
          RegistroAlimento(
            Alimento(
              id: 'malo',
              categoriaId: 1,
              nombre: '',
              cantidad: 1,
              unidad: 'kg',
              ubicacion: 'Despensa',
              fechaIngreso: DateTime(2026, 12, 1),
              fechaVencimiento: DateTime(2026, 12, 2),
            ),
            pendiente: Pendiente.crear,
          ),
          RegistroAlimento(_leche(), pendiente: Pendiente.crear),
        ],
      );
      await repo.sincronizar();
      expect(servidor.alimentos.single['id'], 'l1');
      expect((await local.alimento('malo'))!.error, contains('nombre'));
      expect(repo.estadoSync.value.error, isNotNull);
      expect(repo.pendientes, 1);
    });

    test('un retiro que ya había llegado (409) se da por subido', () async {
      servidor.alimentos.add(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05'));
      final retiro = Movimiento(
        id: 'm1',
        alimentoId: 'a1',
        nombreAlimento: 'Pan',
        cantidad: 1,
        unidad: 'kg',
        destino: Destino.consumido,
        fecha: DateTime(2026, 12, 1, 10),
      );
      servidor.movimientos.add(retiro.toJson());
      await local.cambiarMovimientos(guardar: [RegistroMovimiento(retiro, pendiente: true)]);
      await repo.sincronizar();
      expect(servidor.movimientos, hasLength(1));
      expect(repo.pendientes, 0);
    });
  });

  group('cuenta y teléfono', () {
    test('otra familia vacía lo guardado; la misma lo conserva', () async {
      await repo.usarFamilia('f1');
      await local.cambiarAlimentos(
        guardar: [RegistroAlimento(_leche(), pendiente: Pendiente.crear)],
      );
      await repo.usarFamilia('f1');
      expect(await local.alimentos(), hasLength(1));
      await repo.usarFamilia('f2');
      expect(await local.alimentos(), isEmpty);
      expect(await local.familia(), 'f2');
    });

    test('la sesión guardada se abre sin conexión y conserva el token', () async {
      servidor.apagado = true;
      final api = ApiNoLoBotes(cliente: servidor.cliente, url: 'http://prueba/api');
      final sesion = ControladorSesion(
        api: api,
        almacen: AlmacenEnMemoria(ServidorSimulado.sesionGuardada()),
        repositorio: RepositorioInventario(api, local: local),
      );
      await sesion.restaurar();
      expect(sesion.sesion, isNotNull);
      expect(sesion.perfilActivo!.nombre, 'Ana');
      expect(api.token, ServidorSimulado.tokenValido);
      expect(await local.familia(), 'f1');
    });

    test('cerrar sesión sube lo pendiente y borra el teléfono', () async {
      final api = ApiNoLoBotes(cliente: servidor.cliente, url: 'http://prueba/api');
      final repositorio = RepositorioInventario(api, local: local);
      final sesion = ControladorSesion(
        api: api,
        almacen: AlmacenEnMemoria(ServidorSimulado.sesionGuardada()),
        repositorio: repositorio,
      );
      await sesion.restaurar();
      await local.cambiarAlimentos(
        guardar: [RegistroAlimento(_leche(), pendiente: Pendiente.crear, perfilId: 'p1')],
      );
      await sesion.cerrarSesion();
      expect(servidor.alimentos.single['id'], 'l1');
      expect(await local.alimentos(), isEmpty);
      expect(await local.familia(), isNull);
    });
  });

  group('AlmacenLocalSqlite (SQLite real, en memoria)', () {
    late AlmacenLocalSqlite sqlite;

    setUpAll(sqfliteFfiInit);
    setUp(() {
      sqlite = AlmacenLocalSqlite(
        fabrica: databaseFactoryFfiNoIsolate,
        ruta: inMemoryDatabasePath,
      );
    });
    tearDown(() => sqlite.cerrar());

    test('guarda y lee alimentos con su estado de sincronización', () async {
      await sqlite.fijarFamilia('f1');
      await sqlite.cambiarAlimentos(
        guardar: [
          RegistroAlimento(_leche(cantidad: 1.25), pendiente: Pendiente.crear, perfilId: 'p1'),
          RegistroAlimento(
            Alimento.fromJson(ServidorSimulado.alimento('a1', 'Pan', '2026-12-05', tieneFoto: true)),
          ),
        ],
      );
      final leche = (await sqlite.alimento('l1'))!;
      expect(leche.alimento.cantidad, 1.25);
      expect(leche.alimento.fechaVencimiento, DateTime(2026, 12, 9));
      expect(leche.pendiente, Pendiente.crear);
      expect(leche.perfilId, 'p1');
      final pan = (await sqlite.alimento('a1'))!;
      expect(pan.alimento.tieneFoto, isTrue);
      expect(pan.alimento.fotoActualizadaEn, isNotNull);
      expect(pan.pendiente, Pendiente.ninguno);
      expect(await sqlite.familia(), 'f1');

      await sqlite.cambiarAlimentos(borrar: ['a1']);
      expect((await sqlite.alimentos()).map((r) => r.id), ['l1']);
    });

    test('guarda retiros, filtra por alimento y se vacía', () async {
      Movimiento retiro(String id, String alimento) => Movimiento(
        id: id,
        alimentoId: alimento,
        nombreAlimento: 'Pan',
        cantidad: 0.5,
        unidad: 'kg',
        destino: Destino.regalado,
        fecha: DateTime.utc(2026, 12, 1, 15),
        perfilId: 'p1',
        perfil: 'Ana',
      );
      await sqlite.cambiarMovimientos(
        guardar: [
          RegistroMovimiento(retiro('m1', 'a1'), pendiente: true),
          RegistroMovimiento(retiro('m2', 'a2')),
        ],
      );
      final deA1 = await sqlite.movimientos(alimentoId: 'a1');
      expect(deA1.single.pendiente, isTrue);
      expect(deA1.single.movimiento.destino, Destino.regalado);
      expect(deA1.single.movimiento.perfil, 'Ana');
      expect(deA1.single.movimiento.fecha, DateTime.utc(2026, 12, 1, 15));
      expect(await sqlite.movimientos(), hasLength(2));

      await sqlite.fijarFamilia('f1');
      await sqlite.vaciar();
      expect(await sqlite.movimientos(), isEmpty);
      expect(await sqlite.familia(), isNull);
    });

    test('el repositorio funciona igual sobre SQLite', () async {
      final repositorio = servidor.repositorio(local: sqlite)..perfilId = 'p1';
      servidor.apagado = true;
      await repositorio.guardar(_leche(), nuevo: true);
      expect((await sqlite.alimento('l1'))!.pendiente, Pendiente.crear);
      servidor.apagado = false;
      await repositorio.sincronizar();
      expect(servidor.alimentos.single['id'], 'l1');
      expect((await sqlite.alimento('l1'))!.pendiente, Pendiente.ninguno);
    });
  });
}
