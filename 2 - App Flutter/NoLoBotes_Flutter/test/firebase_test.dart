// Entrar con Firebase Authentication (RF-23), la segunda vía junto al ingreso propio.
//
// Nada de esto necesita un proyecto de Firebase ni red: FirebaseFalso hace de Firebase
// y ServidorSimulado responde /auth/firebase como el Express real. Lo que se prueba es
// que la app cambie el ID token por una sesión de NoLoBotes y que, si Firebase no está
// configurado, no prometa un botón que no funciona.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nolobotes/repositories/inventario.dart';
import 'package:nolobotes/servicios/api_nolobotes.dart';
import 'package:nolobotes/servicios/autenticacion_firebase.dart';
import 'package:nolobotes/servicios/controlador_sesion.dart';

import 'servidor_simulado.dart';

void main() {
  late ServidorSimulado servidor;

  setUp(() => servidor = ServidorSimulado());

  ControladorSesion controlador({AutenticacionFirebase? firebase}) {
    final api = ApiNoLoBotes(cliente: servidor.cliente, url: 'http://prueba/api');
    return ControladorSesion(
      api: api,
      almacen: AlmacenEnMemoria(),
      repositorio: RepositorioInventario(api),
      firebase: firebase ?? FirebaseFalso(),
    );
  }

  group('ControladorSesion con Firebase', () {
    test('entrar con Firebase deja una sesión normal de NoLoBotes', () async {
      final c = controlador();
      await c.entrarConFirebase('demo@nolobotes.test', 'Demo1234');

      expect(c.sesion, isNotNull);
      expect(c.sesion!.familia.correo, 'demo@nolobotes.test');
      // El token es el del servidor NoLoBotes, no el de Firebase.
      expect(c.sesion!.token, ServidorSimulado.tokenValido);
      expect(c.api.token, ServidorSimulado.tokenValido);
      expect(servidor.solicitudes, contains('POST /api/auth/firebase'));
    });

    test('el ID token viaja al servidor; la contraseña se queda en Firebase', () async {
      final firebase = FirebaseFalso();
      await controlador(firebase: firebase)
          .entrarConFirebase('demo@nolobotes.test', 'Demo1234');

      expect(firebase.llamadas, ['entrar demo@nolobotes.test']);
      // El ingreso propio del servidor no se usó.
      expect(servidor.solicitudes, isNot(contains('POST /api/auth/ingreso')));
    });

    test('una contraseña mala la rechaza Firebase, sin llamar al servidor', () async {
      final c = controlador();
      await expectLater(
        c.entrarConFirebase('demo@nolobotes.test', 'equivocada'),
        throwsA(isA<ErrorAutenticacion>()),
      );
      expect(c.sesion, isNull);
      expect(servidor.solicitudes, isEmpty);
    });

    test('un token que el servidor no verifica deja la sesión cerrada', () async {
      // Firebase dice que todo bien, pero el servidor no reconoce ese token.
      final c = controlador(
        firebase: _FirebaseQueDevuelve('token-que-el-servidor-rechaza'),
      );
      await expectLater(
        c.entrarConFirebase('demo@nolobotes.test', 'Demo1234'),
        throwsA(
          isA<ApiException>().having((e) => e.codigo, 'código', 401),
        ),
      );
      expect(c.sesion, isNull);
    });

    test('sin Firebase en el servidor el error lo dice (503)', () async {
      servidor.firebaseSinConfigurar = true;
      await expectLater(
        controlador().entrarConFirebase('demo@nolobotes.test', 'Demo1234'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.codigo, 'código', 503)
              .having((e) => e.mensaje, 'mensaje', contains('Firebase')),
        ),
      );
    });

    test('crear la cuenta en Firebase crea también la familia', () async {
      final firebase = FirebaseFalso();
      final c = controlador(firebase: firebase);
      await c.crearCuentaConFirebase(
        correo: 'nueva@nolobotes.test',
        clave: 'ClaveSegura1',
        nombreFamilia: 'Familia Nueva',
        nombrePerfil: 'Rosa',
      );

      expect(firebase.llamadas, ['crearCuenta nueva@nolobotes.test']);
      expect(c.sesion!.familia.nombre, 'Familia Nueva');
      expect(c.sesion!.perfiles.map((p) => p.nombre), ['Rosa']);
    });

    test('cerrar sesión cierra también la de Firebase', () async {
      final firebase = FirebaseFalso();
      final c = controlador(firebase: firebase);
      await c.entrarConFirebase('demo@nolobotes.test', 'Demo1234');
      await c.cerrarSesion();

      expect(firebase.llamadas, contains('salir'));
      expect(c.sesion, isNull);
      expect(c.api.token, isNull);
    });

    test('sin Firebase configurado el controlador lo dice y no lo ofrece', () async {
      final c = controlador(firebase: const AutenticacionFirebaseNula());
      expect(c.firebaseDisponible, isFalse);
      await expectLater(
        c.entrarConFirebase('demo@nolobotes.test', 'Demo1234'),
        throwsA(isA<ErrorAutenticacion>()),
      );
    });

    test('con Firebase disponible el controlador lo ofrece', () {
      expect(controlador().firebaseDisponible, isTrue);
    });
  });

  group('Pantalla de ingreso', () {
    testWidgets('sin Firebase no aparece el botón: no se promete lo que no hay',
        (tester) async {
      await tester.pumpWidget(servidor.app(sinSesion: true));
      await tester.pumpAndSettle();

      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.text('Entrar con Firebase'), findsNothing);
    });

    testWidgets('con Firebase aparecen las dos vías', (tester) async {
      await tester.pumpWidget(
        servidor.app(sinSesion: true, firebase: FirebaseFalso()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.text('Entrar con Firebase'), findsOneWidget);
    });

    testWidgets('el botón de Firebase usa el mismo formulario y entra',
        (tester) async {
      final firebase = FirebaseFalso();
      await tester.pumpWidget(servidor.app(sinSesion: true, firebase: firebase));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo'),
        'demo@nolobotes.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contraseña'),
        'Demo1234',
      );
      await tester.tap(find.text('Entrar con Firebase'));
      await tester.pumpAndSettle();

      expect(firebase.llamadas, ['entrar demo@nolobotes.test']);
      // Ya dentro: la pantalla de ingreso dio paso a «¿Quién eres?».
      expect(find.text('Entrar con Firebase'), findsNothing);
    });

    testWidgets('el error de Firebase se muestra en la pantalla', (tester) async {
      await tester.pumpWidget(
        servidor.app(sinSesion: true, firebase: FirebaseFalso()),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Correo'),
        'demo@nolobotes.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contraseña'),
        'equivocada',
      );
      await tester.tap(find.text('Entrar con Firebase'));
      await tester.pumpAndSettle();

      expect(
        find.text('Correo o contraseña incorrectos en Firebase.'),
        findsOneWidget,
      );
      // Sigue en el ingreso y el botón vuelve a estar disponible.
      expect(find.text('Entrar con Firebase'), findsOneWidget);
    });

    testWidgets('al cambiar a crear cuenta el botón lo refleja', (tester) async {
      await tester.pumpWidget(
        servidor.app(sinSesion: true, firebase: FirebaseFalso()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Crear una cuenta nueva'));
      await tester.pumpAndSettle();

      expect(find.text('Crear cuenta con Firebase'), findsOneWidget);
      expect(find.text('Entrar con Firebase'), findsNothing);
    });
  });
}

/// Firebase que entra siempre y devuelve el token que se le indique: sirve para
/// probar qué hace la app cuando el servidor rechaza un token que Firebase aceptó.
class _FirebaseQueDevuelve implements AutenticacionFirebase {
  final String token;
  const _FirebaseQueDevuelve(this.token);

  @override
  bool get disponible => true;

  @override
  Future<String> entrar(String correo, String clave) async => token;

  @override
  Future<String> crearCuenta(String correo, String clave) async => token;

  @override
  Future<void> salir() async {}
}
