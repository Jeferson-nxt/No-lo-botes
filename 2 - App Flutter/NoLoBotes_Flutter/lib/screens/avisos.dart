import 'package:flutter/material.dart';

import '../models/alimento.dart';
import '../models/avisos.dart';
import '../servicios/controlador_avisos.dart';
import '../widgets/proveedor_avisos.dart';
import 'comunes.dart';

/// Ajustes de los recordatorios de vencimiento (PB-06, regla RN-16).
class PantallaAvisos extends StatefulWidget {
  const PantallaAvisos({super.key});

  @override
  State<PantallaAvisos> createState() => _PantallaAvisosState();
}

class _PantallaAvisosState extends State<PantallaAvisos> {
  bool _pedido = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_pedido) {
      _pedido = true;
      final controlador = ProveedorAvisos.de(context);
      if (!controlador.cargado) controlador.cargar();
    }
  }

  Future<void> _probar(ControladorAvisos controlador) async {
    final texto = await controlador.probarAhora();
    if (mounted) mostrarMensaje(context, texto.toString());
  }

  @override
  Widget build(BuildContext context) {
    final controlador = ProveedorAvisos.de(context);
    final preferencias = controlador.preferencias;
    final colores = Theme.of(context).colorScheme;
    final textos = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Avisos de vencimiento')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Text(
              'NoLoBotes revisa tu inventario y te avisa por la mañana, a las '
              '${PlanificadorAvisos.hora}:00, de lo que está por vencer. '
              'Funciona con la app cerrada.',
              style: textos.bodyMedium,
            ),
          ),

          if (preferencias.activo && !controlador.permisoConcedido)
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              color: colores.errorContainer,
              child: ListTile(
                leading: Icon(
                  Icons.notifications_off_outlined,
                  color: colores.onErrorContainer,
                ),
                title: Text(
                  'Android no está dejando mostrar los avisos',
                  style: TextStyle(color: colores.onErrorContainer),
                ),
                subtitle: Text(
                  'Sin este permiso los recordatorios no llegan, aunque estén '
                  'encendidos aquí.',
                  style: TextStyle(color: colores.onErrorContainer),
                ),
                trailing: TextButton(
                  onPressed: controlador.pedirPermiso,
                  child: const Text('Conceder'),
                ),
              ),
            ),

          SwitchListTile(
            value: preferencias.aviso48h,
            onChanged: (valor) => controlador.cambiar(aviso48h: valor),
            title: const Text('Avisar con 48 horas'),
            subtitle: const Text('Lo que vence hoy, mañana y en 2 días'),
            secondary: const Icon(Icons.schedule),
          ),
          SwitchListTile(
            value: preferencias.aviso24h,
            onChanged: (valor) => controlador.cambiar(aviso24h: valor),
            title: const Text('Avisar con 24 horas'),
            subtitle: const Text('Lo que vence hoy y mañana'),
            secondary: const Icon(Icons.today),
          ),

          const Divider(height: 32),

          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Probar aviso ahora'),
            subtitle: Text(
              preferencias.activo
                  ? 'Muestra el aviso que te tocaría hoy'
                  : 'Vista previa de lo que vence en 48 horas',
            ),
            onTap: () => _probar(controlador),
          ),
          ListTile(
            leading: const Icon(Icons.event_available_outlined),
            title: const Text('Avisos programados'),
            subtitle: Text(
              preferencias.activo
                  ? '${controlador.programados} en los próximos '
                        '${PlanificadorAvisos.diasPlanificados} días'
                  : 'Ninguno: los recordatorios están apagados',
            ),
          ),

          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              preferencias.activo
                  ? 'Qué se avisaría hoy'
                  : 'Qué vence en las próximas 48 horas',
              style: textos.titleMedium,
            ),
          ),
          _Resumen(resumen: controlador.resumenDeHoy),
        ],
      ),
    );
  }
}

/// Lista, agrupada por cuándo vence, de lo que entra en el aviso.
class _Resumen extends StatelessWidget {
  final ResumenAviso resumen;
  const _Resumen({required this.resumen});

  @override
  Widget build(BuildContext context) {
    if (resumen.vacio) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Text('Todo en orden: nada por vencer.'),
      );
    }
    final colores = Theme.of(context).colorScheme;
    return Column(
      children: [
        _grupo(context, 'Hoy', resumen.hoy, colores.tertiary),
        _grupo(context, 'Mañana', resumen.manana, colores.tertiary),
        _grupo(context, 'En 2 días', resumen.enDosDias, colores.primary),
        _grupo(
          context,
          'Ya vencidos, revísalos',
          resumen.vencidos,
          colores.error,
        ),
      ],
    );
  }

  Widget _grupo(
    BuildContext context,
    String titulo,
    List<Alimento> alimentos,
    Color color,
  ) {
    if (alimentos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            '$titulo · ${alimentos.length}',
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: color),
          ),
        ),
        for (final a in alimentos)
          ListTile(
            dense: true,
            leading: Icon(iconoCategoria(a.categoriaId), color: color),
            title: Text(a.nombre),
            subtitle: Text(
              '${formatoCantidad(a.cantidad)} ${a.unidad} · ${a.ubicacion} · '
              'vence ${formatoFecha(a.fechaVencimiento)}',
            ),
          ),
      ],
    );
  }
}
