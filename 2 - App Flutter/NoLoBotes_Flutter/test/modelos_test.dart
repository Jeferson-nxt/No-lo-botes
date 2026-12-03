import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nolobotes/models/alimento.dart';
import 'package:nolobotes/models/validacion.dart';
import 'package:nolobotes/servicios/api_nolobotes.dart';

import 'servidor_simulado.dart';

void main() {
  group('Modelo Alimento', () {
    test('lee el JSON del servidor y arma el cuerpo del PUT sin id', () {
      final a = Alimento.fromJson(
        ServidorSimulado.alimento(
          'a1',
          'Queso fresco',
          '2026-11-25',
          cantidad: 0.5,
        ),
      );
      expect(a.nombre, 'Queso fresco');
      expect(a.cantidad, 0.5);
      expect(a.fechaVencimiento, DateTime(2026, 11, 25));
      expect(a.toJson()['fechaVencimiento'], '2026-11-25');
      expect(a.toJson(conId: false).containsKey('id'), isFalse);
    });

    test('RN-05: clasifica el vencimiento respecto de hoy', () {
      final hoy = DateTime(2026, 11, 7, 18, 30);
      Alimento vence(String f) =>
          Alimento.fromJson(ServidorSimulado.alimento('x', 'X', f));
      expect(vence('2026-11-06').estado(hoy), EstadoVencimiento.vencido);
      expect(vence('2026-11-07').estado(hoy), EstadoVencimiento.hoy);
      expect(vence('2026-11-09').estado(hoy), EstadoVencimiento.pronto);
      expect(vence('2026-11-10').estado(hoy), EstadoVencimiento.conTiempo);
    });

    test('formatea cantidades sin ceros sobrantes', () {
      expect(formatoCantidad(2), '2');
      expect(formatoCantidad(1.5), '1.5');
      expect(formatoCantidad(10), '10');
      expect(formatoCantidad(1 / 3), '0.33');
    });
  });

  group('Validaciones', () {
    test('formulario: nombre, cantidad y fechas (RN-02, RN-03)', () {
      expect(validarNombre('  '), isNotNull);
      expect(validarNombre('Leche'), isNull);
      expect(validarCantidad('0'), isNotNull);
      expect(validarCantidad('1,5'), isNull);
      expect(
        validarFechas(DateTime(2026, 11, 7), DateTime(2026, 11, 6)),
        'El vencimiento no puede ser anterior al ingreso.',
      );
    });

    test(
      'RN-14: el retiro no supera lo disponible y redondea lo que queda',
      () {
        expect(validarRetiro('3', 2), 'Solo tienes 2 disponible.');
        expect(validarRetiro('-1', 2), isNotNull);
        expect(validarRetiro('0.5', 2), isNull);
        expect(restante(1, 0.3), 0.7);
        expect(restante(1, 1), 0);
      },
    );

    test('genera identificadores UUID v4', () {
      expect(
        generarId(),
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
    });

    test('impacto: porcentaje aprovechado', () {
      Movimiento m(Destino d) => Movimiento(
        id: 'm',
        alimentoId: 'a',
        nombreAlimento: 'A',
        cantidad: 1,
        unidad: 'kg',
        destino: d,
        fecha: DateTime(2026, 11, 7),
      );
      final r = ResumenImpacto.de([
        m(Destino.consumido),
        m(Destino.regalado),
        m(Destino.desperdiciado),
      ]);
      expect(r.aprovechados, 2);
      expect(r.porcentajeAprovechado, 67);
    });
  });

  group('Cliente REST', () {
    ApiNoLoBotes api(MockClient c, {Duration? espera}) => ApiNoLoBotes(
      cliente: c,
      url: 'http://prueba/api',
      espera: espera ?? const Duration(seconds: 15),
    );

    test('400 muestra el mensaje del servidor con su código', () async {
      final c = MockClient(
        (_) async => http.Response('{"error":"El nombre es obligatorio"}', 400),
      );
      await expectLater(
        api(c).estado(),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.mensaje,
                'mensaje',
                'El nombre es obligatorio (400).',
              )
              .having((e) => e.codigo, 'codigo', 400),
        ),
      );
    });

    test('503, servidor apagado, JSON roto y tiempo agotado', () async {
      Future<String> mensaje(MockClient c, {Duration? espera}) async {
        try {
          await api(c, espera: espera).alimentos();
          return 'sin error';
        } on ApiException catch (e) {
          return e.mensaje;
        }
      }

      expect(
        await mensaje(MockClient((_) async => http.Response('{}', 503))),
        contains('(503)'),
      );
      expect(
        await mensaje(
          MockClient((r) async => throw http.ClientException('x', r.url)),
        ),
        'No se pudo conectar con el servidor NoLoBotes.',
      );
      expect(
        await mensaje(MockClient((_) async => http.Response('{roto', 200))),
        'El servidor devolvió datos no válidos.',
      );
      expect(
        await mensaje(
          MockClient((_) async {
            await Future<void>.delayed(const Duration(milliseconds: 200));
            return http.Response('[]', 200);
          }),
          espera: const Duration(milliseconds: 20),
        ),
        'El servidor tardó demasiado en responder.',
      );
    });

    test('RN-20: no envía DELETE si el alimento tiene retiros', () async {
      final servidor = ServidorSimulado()
        ..alimentos.add(ServidorSimulado.alimento('a1', 'Tomate', '2026-11-20'))
        ..movimientos.add({
          'id': 'm1',
          'alimentoId': 'a1',
          'nombreAlimento': 'Tomate',
          'cantidad': 0.5,
          'unidad': 'kg',
          'destino': 'USADO',
          'fecha': '2026-11-07T10:00:00.000Z',
        });
      final repo = servidor.repositorio();
      final tomate = Alimento.fromJson(servidor.alimentos.first);
      await expectLater(repo.eliminar(tomate), throwsA(isA<ApiException>()));
      expect(
        servidor.solicitudes.where((s) => s.startsWith('DELETE')),
        isEmpty,
      );
    });
  });
}
