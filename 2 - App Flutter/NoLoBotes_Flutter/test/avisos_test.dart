import 'package:flutter_test/flutter_test.dart';
import 'package:nolobotes/models/alimento.dart';
import 'package:nolobotes/models/avisos.dart';
import 'package:nolobotes/servicios/controlador_avisos.dart';
import 'package:nolobotes/servicios/notificador_avisos.dart';
import 'package:nolobotes/servicios/preferencias_avisos.dart';

/// 11/11/2026, el día del corte. Las pruebas no dependen del reloj real.
final hoy = DateTime(2026, 11, 11);

Alimento alimento(String nombre, DateTime vence, {bool activo = true}) =>
    Alimento(
      id: nombre,
      categoriaId: 3,
      nombre: nombre,
      cantidad: 1,
      unidad: 'unidad',
      ubicacion: 'Refrigerador',
      fechaIngreso: DateTime(2026, 11, 1),
      fechaVencimiento: vence,
      activo: activo,
    );

/// El inventario del ejemplo de la nota: leche hoy, pan mañana, yogur vencido.
final inventario = [
  alimento('Leche', hoy),
  alimento('Pan', hoy.add(const Duration(days: 1))),
  alimento('Queso', hoy.add(const Duration(days: 2))),
  alimento('Arroz', hoy.add(const Duration(days: 9))),
  alimento('Yogur', hoy.subtract(const Duration(days: 2))),
];

void main() {
  group('RN-16: qué se avisa según las preferencias', () {
    test('con 48 h avisa hoy, mañana, en 2 días y lo vencido', () {
      final r = PoliticaAvisos.resumen(
        inventario,
        hoy,
        const PreferenciasAviso(aviso48h: true, aviso24h: true),
      );
      expect(r.hoy.map((a) => a.nombre), ['Leche']);
      expect(r.manana.map((a) => a.nombre), ['Pan']);
      expect(r.enDosDias.map((a) => a.nombre), ['Queso']);
      expect(r.vencidos.map((a) => a.nombre), ['Yogur']);
      expect(r.porVencer.length, 3);
    });

    test('con solo 24 h no avisa lo del tercer día', () {
      final r = PoliticaAvisos.resumen(
        inventario,
        hoy,
        const PreferenciasAviso(aviso24h: true),
      );
      expect(r.hoy.map((a) => a.nombre), ['Leche']);
      expect(r.manana.map((a) => a.nombre), ['Pan']);
      expect(r.enDosDias, isEmpty);
      // Lo vencido sí entra: hay un aviso activo.
      expect(r.vencidos.map((a) => a.nombre), ['Yogur']);
    });

    test('sin ningún aviso activo no se avisa nada, ni lo vencido', () {
      final r = PoliticaAvisos.resumen(
        inventario,
        hoy,
        const PreferenciasAviso(),
      );
      expect(r.vacio, isTrue);
      expect(r.vencidos, isEmpty);
    });

    test('los alimentos retirados quedan fuera', () {
      final r = PoliticaAvisos.resumen(
        [alimento('Leche', hoy, activo: false)],
        hoy,
        const PreferenciasAviso(aviso48h: true, aviso24h: true),
      );
      expect(r.vacio, isTrue);
    });

    test('la hora del momento no corre el día', () {
      final r = PoliticaAvisos.resumen(
        inventario,
        DateTime(2026, 11, 11, 23, 59),
        const PreferenciasAviso(aviso48h: true, aviso24h: true),
      );
      expect(r.hoy.map((a) => a.nombre), ['Leche']);
    });
  });

  group('Texto del aviso', () {
    test('arma el mensaje del ejemplo de la nota', () {
      final texto = MensajeAviso.construir(
        PoliticaAvisos.resumen(
          inventario,
          hoy,
          const PreferenciasAviso(aviso48h: true, aviso24h: true),
        ),
        manual: false,
      )!;
      expect(texto.titulo, '3 alimentos por vencer');
      expect(texto.lineas, [
        'Hoy: Leche',
        'Mañana: Pan',
        'En 2 días: Queso',
        'Ya vencidos, revísalos: Yogur',
      ]);
    });

    test('un solo alimento va en singular', () {
      final texto = MensajeAviso.construir(
        PoliticaAvisos.resumen(
          [alimento('Leche', hoy)],
          hoy,
          const PreferenciasAviso(aviso24h: true),
        ),
        manual: false,
      )!;
      expect(texto.titulo, '1 alimento por vencer');
    });

    test('solo vencidos: el título lo dice', () {
      final texto = MensajeAviso.construir(
        PoliticaAvisos.resumen(
          [alimento('Yogur', hoy.subtract(const Duration(days: 2)))],
          hoy,
          const PreferenciasAviso(aviso24h: true),
        ),
        manual: false,
      )!;
      expect(texto.titulo, '1 alimento con fecha vencida');
    });

    test('el chequeo automático calla cuando no hay nada', () {
      final vacio = PoliticaAvisos.resumen(
        const [],
        hoy,
        const PreferenciasAviso(aviso48h: true, aviso24h: true),
      );
      expect(MensajeAviso.construir(vacio, manual: false), isNull);
      expect(
        MensajeAviso.construir(vacio, manual: true)?.titulo,
        'Todo en orden',
      );
    });
  });

  group('Planificación de los avisos', () {
    test('deja un aviso por día con algo que decir', () {
      final planes = PlanificadorAvisos.planificar(
        inventario,
        DateTime(2026, 11, 11, 7),
        const PreferenciasAviso(aviso48h: true, aviso24h: true),
      );
      // Todos a las 9:00 y en orden.
      expect(
        planes.every((p) => p.fecha.hour == PlanificadorAvisos.hora),
        true,
      );
      expect(planes.first.fecha, DateTime(2026, 11, 11, 9));
      expect(planes.first.texto.titulo, '3 alimentos por vencer');

      // El 13/11 ya solo queda Queso por vencer ese día.
      final trece = planes.firstWhere((p) => p.fecha.day == 13);
      expect(trece.texto.lineas.first, 'Hoy: Queso');

      // El 15/11 no vence nada, pero los vencidos se siguen avisando.
      final quince = planes.where((p) => p.fecha.day == 15);
      expect(quince.single.texto.titulo, '4 alimentos con fecha vencida');
    });

    test('pasada la hora del aviso ya no programa el de hoy', () {
      final planes = PlanificadorAvisos.planificar(
        inventario,
        DateTime(2026, 11, 11, 10),
        const PreferenciasAviso(aviso48h: true, aviso24h: true),
      );
      expect(planes.first.fecha, DateTime(2026, 11, 12, 9));
    });

    test('con los avisos apagados no programa nada', () {
      expect(
        PlanificadorAvisos.planificar(
          inventario,
          hoy,
          const PreferenciasAviso(),
        ),
        isEmpty,
      );
    });
  });

  group('Controlador de avisos', () {
    ControladorAvisos crear([PreferenciasAviso? iniciales]) =>
        ControladorAvisos(
          almacen: AlmacenAvisosMemoria(iniciales ?? const PreferenciasAviso()),
          notificador: const NotificadorNulo(),
        );

    test('encender 48 h enciende también 24 h y guarda', () async {
      final almacen = AlmacenAvisosMemoria();
      final c = ControladorAvisos(
        almacen: almacen,
        notificador: const NotificadorNulo(),
      );
      await c.cargar();
      await c.cambiar(aviso48h: true);
      expect(c.preferencias.aviso48h, isTrue);
      expect(c.preferencias.aviso24h, isTrue);
      expect(almacen.valor.aviso48h, isTrue);
    });

    test('apagar 24 h apaga las dos: no existe «solo el tercer día»', () async {
      final c = crear(const PreferenciasAviso(aviso48h: true, aviso24h: true));
      await c.cargar();
      await c.cambiar(aviso24h: false);
      expect(c.preferencias.activo, isFalse);
    });

    test('al sincronizar el inventario quedan avisos programados', () async {
      final c = crear(const PreferenciasAviso(aviso48h: true, aviso24h: true));
      await c.cargar();
      await c.sincronizar(inventario);
      expect(c.programados, greaterThan(0));
    });

    test(
      'probar aviso con los recordatorios apagados da la vista previa',
      () async {
        // Este caso mira el reloj real, así que el inventario se arma relativo
        // a hoy y la prueba no caduca mañana.
        final ahora = DateTime.now();
        final hoyReal = soloFecha(ahora);
        final c = crear();
        await c.cargar();
        await c.sincronizar([alimento('Leche', hoyReal)]);
        expect(c.programados, 0, reason: 'apagados: no se programa nada');
        final texto = await c.probarAhora();
        expect(texto.titulo, '1 alimento por vencer');
        expect(c.resumenDeHoy.hoy.single.nombre, 'Leche');
      },
    );
  });
}
