import 'package:flutter/material.dart';

import '../app/rutas_app.dart';
import '../app/version_app.dart';
import '../models/ajustes.dart';
import '../servicios/api_nolobotes.dart';
import '../servicios/api_recetas.dart';
import '../widgets/proveedor_ajustes.dart';
import '../widgets/proveedor_avisos.dart';
import '../widgets/proveedor_inventario.dart';
import '../widgets/proveedor_recetas.dart';
import '../widgets/proveedor_sesion.dart';
import 'comunes.dart';

/// «A tu manera»: la cuenta de la familia, los avisos, cómo se ve la app y las
/// dos pruebas de conexión que se muestran en la demostración.
class PantallaAjustes extends StatefulWidget {
  const PantallaAjustes({super.key});

  @override
  State<PantallaAjustes> createState() => _PantallaAjustesState();
}

class _PantallaAjustesState extends State<PantallaAjustes> {
  bool _pedido = false;

  /// Resultado de la última prueba del servicio de recetas, si se hizo alguna.
  PruebaServicio? _pruebaRecetas;
  bool _probandoRecetas = false;

  /// Lo mismo para el servidor NoLoBotes.
  String? _pruebaServidor;
  bool _probandoServidor = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_pedido) {
      _pedido = true;
      final avisos = ProveedorAvisos.de(context);
      if (!avisos.cargado) avisos.cargar();
      final ajustes = ProveedorAjustes.de(context);
      if (!ajustes.cargado) ajustes.cargar();
    }
  }

  Future<void> _cerrarSesion() async {
    final controlador = ProveedorSesion.de(context);
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: const Text(
          'Tu inventario sigue guardado en la cuenta de la familia. En este '
          'teléfono se deja de ver hasta que vuelvas a entrar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contexto, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmado == true) await controlador.cerrarSesion();
  }

  Future<void> _probarRecetas() async {
    final repositorio = ProveedorRecetas.de(context);
    setState(() => _probandoRecetas = true);
    final prueba = await repositorio.probarServicio();
    if (!mounted) return;
    setState(() {
      _pruebaRecetas = prueba;
      _probandoRecetas = false;
    });
  }

  Future<void> _probarServidor() async {
    final repositorio = ProveedorInventario.de(context);
    setState(() => _probandoServidor = true);
    final reloj = Stopwatch()..start();
    String resultado;
    try {
      final estado = await repositorio.estado();
      resultado =
          'GET /api/estado\n'
          'Código: 200 · ${reloj.elapsedMilliseconds} ms\n'
          '${estado.servicio} ${estado.version} · base de datos '
          '${estado.baseDeDatos} · ${estado.alimentosActivos} alimentos activos';
    } on ApiException catch (e) {
      resultado =
          'GET /api/estado\n'
          'Código: ${e.codigo ?? 'sin respuesta'} · '
          '${reloj.elapsedMilliseconds} ms\n${e.mensaje}';
    }
    if (!mounted) return;
    setState(() {
      _pruebaServidor = resultado;
      _probandoServidor = false;
    });
  }

  Future<void> _probarAviso() async {
    final controlador = ProveedorAvisos.de(context);
    final texto = await controlador.probarAhora();
    if (mounted) mostrarMensaje(context, texto.toString());
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ProveedorSesion.de(context);
    final avisos = ProveedorAvisos.de(context);
    final ajustes = ProveedorAjustes.de(context);
    final preferencias = avisos.preferencias;
    final textos = Theme.of(context).textTheme;
    final colores = Theme.of(context).colorScheme;
    final familia = sesion.sesion?.familia;
    final perfil = sesion.perfilActivo;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(
        key: const Key('lista-ajustes'),
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
        children: [
          _Titulo('Cuenta familiar'),
          ListTile(
            leading: CircleAvatar(child: Text(perfil?.inicial ?? '?')),
            title: Text(familia?.nombre ?? 'Sin cuenta'),
            subtitle: Text(
              familia == null
                  ? 'Vuelve a entrar para ver tu inventario.'
                  : '${familia.correo}\nestás como ${perfil?.nombre ?? 'sin perfil'}',
            ),
            isThreeLine: familia != null,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                OutlinedButton(
                  onPressed: sesion.cambiarPerfil,
                  child: const Text('Cambiar de perfil'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _cerrarSesion,
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),

          const Divider(height: 32),
          _Titulo('Avisos de vencimiento'),
          if (preferencias.activo && !avisos.permisoConcedido)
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
                trailing: TextButton(
                  onPressed: avisos.pedirPermiso,
                  child: const Text('Conceder'),
                ),
              ),
            ),
          SwitchListTile(
            value: preferencias.aviso48h,
            onChanged: (valor) => avisos.cambiar(aviso48h: valor),
            title: const Text('Avisar con 48 horas'),
            subtitle: const Text('Lo que vence hoy, mañana y en 2 días'),
            secondary: const Icon(Icons.schedule),
          ),
          SwitchListTile(
            value: preferencias.aviso24h,
            onChanged: (valor) => avisos.cambiar(aviso24h: valor),
            title: const Text('Avisar con 24 horas'),
            subtitle: const Text('Lo que vence hoy y mañana'),
            secondary: const Icon(Icons.today),
          ),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('Probar aviso ahora'),
            subtitle: const Text('Muestra el aviso sin esperar a la mañana'),
            onTap: _probarAviso,
          ),
          ListTile(
            leading: const Icon(Icons.event_available_outlined),
            title: const Text('Ver qué se avisaría'),
            subtitle: const Text('La lista de lo que entra en el aviso de hoy'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(context, RutasApp.avisos),
          ),

          const Divider(height: 32),
          _Titulo('Inventario'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Con qué orden se lista:', style: textos.bodyMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SegmentedButton<OrdenInventario>(
              segments: [
                for (final orden in OrdenInventario.values)
                  ButtonSegment(
                    value: orden,
                    label: Text(orden.corta),
                    tooltip: orden.etiqueta,
                  ),
              ],
              selected: {ajustes.ajustes.orden},
              onSelectionChanged: (elegido) =>
                  ajustes.cambiarOrden(elegido.first),
            ),
          ),

          const Divider(height: 32),
          _Titulo('Apariencia'),
          SwitchListTile(
            value: ajustes.ajustes.temaOscuro,
            onChanged: ajustes.cambiarTema,
            title: const Text('Tema oscuro'),
            subtitle: const Text('Colores claros sobre fondo oscuro'),
            secondary: const Icon(Icons.dark_mode_outlined),
          ),

          const Divider(height: 32),
          _Titulo('Servicio de recetas'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Las recetas vienen de TheMealDB, un servicio público. Esta '
              'prueba consulta recetas de pollo y muestra qué respondió.',
              style: textos.bodyMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: OutlinedButton.icon(
              onPressed: _probandoRecetas ? null : _probarRecetas,
              icon: const Icon(Icons.wifi_tethering),
              label: Text(
                _probandoRecetas ? 'Consultando…' : 'Probar conexión',
              ),
            ),
          ),
          if (_pruebaRecetas case final prueba?)
            _Resultado(texto: prueba.descripcion),

          const Divider(height: 32),
          _Titulo('Servidor NoLoBotes'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Donde se guarda el inventario de tu familia.\n'
              '${ProveedorInventario.de(context).api.base}',
              style: textos.bodyMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _probandoServidor ? null : _probarServidor,
                  icon: const Icon(Icons.dns_outlined),
                  label: Text(
                    _probandoServidor ? 'Consultando…' : 'Probar estado',
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () =>
                      Navigator.pushNamed(context, RutasApp.servidor),
                  child: const Text('Ver detalle'),
                ),
              ],
            ),
          ),
          if (_pruebaServidor case final texto?) _Resultado(texto: texto),

          const Divider(height: 32),
          _Titulo('Acerca de'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'NoLoBotes $versionApp, hecha en Flutter. El inventario se guarda '
              'en el servidor de tu familia; los avisos y estos ajustes, en '
              'este teléfono.',
              style: textos.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Text(
      texto,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

/// Lo que respondió una prueba de conexión, tal cual, como evidencia.
class _Resultado extends StatelessWidget {
  final String texto;
  const _Resultado({required this.texto});

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 16),
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(texto, style: Theme.of(context).textTheme.bodySmall),
    ),
  );
}
