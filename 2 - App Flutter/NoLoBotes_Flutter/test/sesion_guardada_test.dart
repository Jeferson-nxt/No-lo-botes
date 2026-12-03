// Qué pasa con lo que la app dejó guardado en el teléfono cuando ya no se puede leer:
// porque el formato cambió entre versiones, o porque la escritura se cortó.
// La sesión se guarda aparte del inventario (que va en SQLite, ver offline_test.dart).
// Si no se entiende, se descarta y se vuelve a pedir el ingreso.
import 'package:flutter_test/flutter_test.dart';
import 'package:nolobotes/repositories/inventario.dart';
import 'package:nolobotes/servicios/almacen_sesion.dart';
import 'package:nolobotes/servicios/api_nolobotes.dart';
import 'package:nolobotes/servicios/controlador_sesion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'servidor_simulado.dart';

void main() {
  const perfilesGuardados = [
    {'id': 'p1', 'nombre': 'Ana'},
    {'id': 'p2', 'nombre': 'Luis'},
  ];

  (ControladorSesion, AlmacenEnMemoria) conGuardado(Map<String, dynamic>? guardado) {
    final servidor = ServidorSimulado();
    final api = ApiNoLoBotes(cliente: servidor.cliente, url: 'http://prueba/api');
    final almacen = AlmacenEnMemoria(guardado);
    final sesion = ControladorSesion(
      api: api,
      almacen: almacen,
      repositorio: RepositorioInventario(api),
    );
    return (sesion, almacen);
  }

  group('sesión guardada en el teléfono', () {
    test('con la forma actual: se restaura y se entra directo', () async {
      final (sesion, _) = conGuardado({
        'token': ServidorSimulado.tokenValido,
        'familia': ServidorSimulado.familia,
        'perfiles': perfilesGuardados,
        'perfilActivoId': null,
      });
      await sesion.restaurar();
      expect(sesion.sesion, isNotNull);
      expect(sesion.sesion!.familia.nombre, 'Familia Demo');
    });

    test('guardada por una versión con otro formato: se descarta', () async {
      // Aquí "familia" venía como texto plano y no había perfiles.
      final (sesion, almacen) = conGuardado({
        'token': ServidorSimulado.tokenValido,
        'familia': 'Familia Demo',
      });
      await sesion.restaurar();
      expect(sesion.sesion, isNull, reason: 'debe pedir el ingreso de nuevo');
      expect(almacen.datos, isNull, reason: 'y no debe quedar guardado lo ilegible');
    });

    test('guardada a medias: se descarta en vez de atascar la app', () async {
      final (sesion, almacen) = conGuardado({'token': ServidorSimulado.tokenValido});
      await sesion.restaurar();
      expect(sesion.sesion, isNull);
      expect(almacen.datos, isNull);
    });

    test('sin nada guardado: abre en la pantalla de ingreso', () async {
      final (sesion, _) = conGuardado(null);
      await sesion.restaurar();
      expect(sesion.sesion, isNull);
    });
  });

  group('AlmacenPreferencias', () {
    test('texto corrupto: devuelve null y lo borra', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({
        'nolobotes_sesion': 'esto no es JSON {{{',
      });
      final almacen = AlmacenPreferencias();
      expect(await almacen.leer(), isNull);
      final preferencias = await SharedPreferences.getInstance();
      expect(preferencias.getString('nolobotes_sesion'), isNull,
          reason: 'no debe tropezar con lo mismo en la siguiente apertura');
    });

    test('JSON válido: se lee tal cual', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({
        'nolobotes_sesion': '{"token":"t","familia":{"id":"f1"}}',
      });
      final datos = await AlmacenPreferencias().leer();
      expect(datos?['token'], 't');
    });
  });
}
