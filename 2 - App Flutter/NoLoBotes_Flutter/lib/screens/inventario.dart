import 'package:flutter/material.dart';

import '../app/rutas_app.dart';
import '../models/ajustes.dart';
import '../models/alimento.dart';
import '../repositories/inventario.dart';
import '../servicios/api_nolobotes.dart';
import '../widgets/estado_app.dart';
import '../widgets/proveedor_ajustes.dart';
import '../widgets/proveedor_avisos.dart';
import '../widgets/proveedor_inventario.dart';
import '../widgets/proveedor_sesion.dart';
import 'comunes.dart';

enum AccionAlimento { editar, retirar, recetas, eliminar }

/// Pantalla principal: el inventario guardado en el teléfono (y sincronizado
/// con el servidor), con búsqueda y filtro por categoría.
class Inventario extends StatefulWidget {
  const Inventario({super.key});

  @override
  State<Inventario> createState() => _InventarioState();
}

class _InventarioState extends State<Inventario> {
  Stream<List<Alimento>>? flujo;
  String busqueda = '';
  int? categoria;

  /// Firma del último inventario con el que se reprogramaron los avisos.
  String? _avisosSincronizados;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (flujo == null) {
      final repositorio = ProveedorInventario.de(context);
      flujo = repositorio.alimentos;
      repositorio.cargar();
    }
  }

  /// Vuelve a programar los recordatorios cuando cambia el inventario.
  ///
  /// Se hace después del frame: `build` no debe disparar efectos. La firma
  /// evita reprogramar cuando la lista llega igual que la anterior.
  void _sincronizarAvisos(List<Alimento> lista) {
    final firma = lista
        .where((a) => a.activo)
        .map((a) => '${a.id}:${fechaTexto(a.fechaVencimiento)}')
        .join('|');
    if (firma == _avisosSincronizados) return;
    _avisosSincronizados = firma;
    final controlador = ProveedorAvisos.de(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controlador.sincronizar(lista);
    });
  }

  Future<void> abrir(String ruta, [Object? argumento]) async {
    final mensaje = await Navigator.pushNamed(
      context,
      ruta,
      arguments: argumento,
    );
    if (mounted && mensaje is String) mostrarMensaje(context, mensaje);
  }

  Future<void> eliminar(Alimento alimento) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: Text('¿Eliminar «${alimento.nombre}»?'),
        content: const Text(
          'Úsalo solo si lo registraste por error. Para sacarlo del inventario '
          'usa «Usar / retirar».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(contexto, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(contexto, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    try {
      final mensaje = await ProveedorInventario.de(context).eliminar(alimento);
      if (mounted) mostrarMensaje(context, mensaje);
    } on ApiException catch (e) {
      if (mounted) mostrarMensaje(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repositorio = ProveedorInventario.de(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('NoLoBotes'),
        actions: [
          IconButton(
            tooltip: 'Avisos de vencimiento',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => abrir(RutasApp.avisos),
          ),
          const _MenuCuenta(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => abrir(RutasApp.alimento),
        icon: const Icon(Icons.add),
        label: const Text('Registrar'),
      ),
      body: StreamBuilder<List<Alimento>>(
        stream: flujo,
        builder: (context, estado) {
          if (estado.hasError) {
            return ErrorEnLinea(
              titulo: 'No se pudo cargar el inventario',
              mensaje: '${estado.error}',
              onReintentar: repositorio.cargar,
            );
          }
          final lista = estado.data;
          if (lista == null) {
            return const CargaEnLinea(mensaje: 'Cargando inventario…');
          }
          _sincronizarAvisos(lista);
          return _contenido(lista, repositorio.cargar);
        },
      ),
    );
  }

  Widget _contenido(List<Alimento> lista, Future<void> Function() recargar) {
    final hoy = DateTime.now();
    final texto = busqueda.trim().toLowerCase();
    final visibles = lista
        .where((a) => categoria == null || a.categoriaId == categoria)
        .where((a) => texto.isEmpty || a.nombre.toLowerCase().contains(texto))
        .toList();
    // El servidor entrega la lista por vencimiento (RN-05); si en Ajustes se
    // eligió el orden alfabético, se reordena aquí.
    if (ProveedorAjustes.de(context).ajustes.orden == OrdenInventario.nombre) {
      visibles.sort(
        (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
      );
    }
    final urgentes = lista.where((a) => a.estado(hoy).urgente).length;

    return Column(
      children: [
        _FranjaSincronizacion(onReintentar: recargar),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar alimento',
            ),
            onChanged: (valor) => setState(() => busqueda = valor),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            children: [
              _chip('Todas', null),
              for (final c in Catalogo.categorias) _chip(c.nombre, c.id),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${lista.length} alimentos · $urgentes por vencer',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              if (urgentes > 0)
                TextButton.icon(
                  onPressed: () => abrir(RutasApp.avisos),
                  icon: const Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                  ),
                  label: const Text('Avisos'),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: recargar,
            child: visibles.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: Text(
                          lista.isEmpty
                              ? 'Tu inventario está vacío.\nToca Registrar para empezar.'
                              : 'Ningún alimento coincide con el filtro.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                    itemCount: visibles.length,
                    itemBuilder: (_, i) => TarjetaAlimento(
                      alimento: visibles[i],
                      hoy: hoy,
                      onRetirar: () => abrir(RutasApp.retiro, visibles[i]),
                      onAccion: (accion) => switch (accion) {
                        AccionAlimento.editar => abrir(
                          RutasApp.alimento,
                          visibles[i],
                        ),
                        AccionAlimento.retirar => abrir(
                          RutasApp.retiro,
                          visibles[i],
                        ),
                        AccionAlimento.recetas => abrir(
                          RutasApp.recetas,
                          visibles[i].nombre,
                        ),
                        AccionAlimento.eliminar => eliminar(visibles[i]),
                      },
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _chip(String texto, int? id) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: FilterChip(
      label: Text(texto),
      selected: categoria == id,
      onSelected: (_) => setState(() => categoria = id),
    ),
  );
}

enum _AccionCuenta { cambiarPerfil, cerrarSesion }

/// Muestra quién usa la app ahora y permite cambiar de perfil o salir.
class _MenuCuenta extends StatelessWidget {
  const _MenuCuenta();

  Future<void> cerrarSesion(BuildContext context) async {
    final controlador = ProveedorSesion.de(context);
    final pendientes = ProveedorInventario.de(context).pendientes;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (contexto) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: Text(
          pendientes == 0
              ? 'Tu inventario sigue guardado en la cuenta de la familia.'
              : 'Hay $pendientes ${pendientes == 1 ? 'cambio' : 'cambios'} '
                    'sin subir al servidor. Se intentará subirlos ahora; si no '
                    'hay conexión, se perderán al cerrar la sesión.',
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

  @override
  Widget build(BuildContext context) {
    final controlador = ProveedorSesion.de(context);
    final perfil = controlador.perfilActivo;
    return PopupMenuButton<_AccionCuenta>(
      tooltip: 'Cuenta (${perfil?.nombre ?? 'sin perfil'})',
      onSelected: (accion) => switch (accion) {
        _AccionCuenta.cambiarPerfil => controlador.cambiarPerfil(),
        _AccionCuenta.cerrarSesion => cerrarSesion(context),
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text(
            '${perfil?.nombre ?? ''} · ${controlador.sesion?.familia.nombre ?? ''}',
          ),
        ),
        const PopupMenuItem(
          value: _AccionCuenta.cambiarPerfil,
          child: Text('Cambiar de perfil'),
        ),
        const PopupMenuItem(
          value: _AccionCuenta.cerrarSesion,
          child: Text('Cerrar sesión'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: CircleAvatar(radius: 16, child: Text(perfil?.inicial ?? '?')),
      ),
    );
  }
}

/// Tarjeta reutilizable de un alimento con su estado de vencimiento.
class TarjetaAlimento extends StatelessWidget {
  final Alimento alimento;
  final DateTime hoy;
  final VoidCallback onRetirar;
  final void Function(AccionAlimento) onAccion;

  const TarjetaAlimento({
    super.key,
    required this.alimento,
    required this.hoy,
    required this.onRetirar,
    required this.onAccion,
  });

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    final estado = alimento.estado(hoy);
    final color = colorEstado(estado, colores);
    return Card(
      child: ListTile(
        onTap: onRetirar,
        leading: _MiniaturaAlimento(alimento: alimento, color: color),
        title: alimento.porSubir
            ? Row(
                children: [
                  Flexible(child: Text(alimento.nombre)),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.cloud_upload_outlined,
                    size: 16,
                    color: colores.tertiary,
                    semanticLabel: 'Por subir al servidor',
                  ),
                ],
              )
            : Text(alimento.nombre),
        subtitle: Text(
          '${formatoCantidad(alimento.cantidad)} ${alimento.unidad} · '
          '${alimento.ubicacion}\n'
          '${estado.etiqueta} · vence ${formatoFecha(alimento.fechaVencimiento)}'
          '${alimento.registradoPor == null ? '' : '\nRegistró ${alimento.registradoPor}'}',
        ),
        isThreeLine: true,
        trailing: PopupMenuButton<AccionAlimento>(
          tooltip: 'Opciones de ${alimento.nombre}',
          onSelected: onAccion,
          itemBuilder: (_) => const [
            PopupMenuItem(value: AccionAlimento.editar, child: Text('Editar')),
            PopupMenuItem(
              value: AccionAlimento.retirar,
              child: Text('Usar / retirar'),
            ),
            PopupMenuItem(
              value: AccionAlimento.recetas,
              child: Text('Buscar recetas'),
            ),
            PopupMenuItem(
              value: AccionAlimento.eliminar,
              child: Text('Eliminar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Miniatura de la fila: la foto del alimento si la tiene, y si no el icono de
/// su categoría, como siempre. La imagen se pide al servidor con la sesión de
/// la familia, igual que el resto del inventario.
class _MiniaturaAlimento extends StatelessWidget {
  final Alimento alimento;
  final Color color;
  const _MiniaturaAlimento({required this.alimento, required this.color});

  @override
  Widget build(BuildContext context) {
    final deCategoria = CircleAvatar(
      backgroundColor: color.withValues(alpha: 0.15),
      foregroundColor: color,
      child: Icon(iconoCategoria(alimento.categoriaId)),
    );
    if (!alimento.tieneFoto) return deCategoria;

    final fotos = ProveedorInventario.de(context).fotos;
    final direccion = fotos.direccion(
      alimento.id,
      version: alimento.fotoActualizadaEn,
    );
    if (direccion == null) return deCategoria;

    return CircleAvatar(
      backgroundColor: color.withValues(alpha: 0.15),
      child: ClipOval(
        child: Image.network(
          direccion.toString(),
          headers: fotos.encabezados,
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          // Mientras baja, y si falla, se ve el icono de siempre: la lista
          // nunca se queda con un hueco ni con un error rojo.
          loadingBuilder: (_, hijo, progreso) =>
              progreso == null ? hijo : deCategoria,
          errorBuilder: (_, _, _) => deCategoria,
        ),
      ),
    );
  }
}

/// Franja sobre la lista: avisa si se trabaja sin conexión, cuántos cambios
/// esperan subir al servidor o si el servidor rechazó alguno. Si todo está al
/// día no ocupa espacio.
class _FranjaSincronizacion extends StatelessWidget {
  final Future<void> Function() onReintentar;
  const _FranjaSincronizacion({required this.onReintentar});

  @override
  Widget build(BuildContext context) {
    final repositorio = ProveedorInventario.de(context);
    return ValueListenableBuilder<EstadoSincronizacion>(
      valueListenable: repositorio.estadoSync,
      builder: (context, estado, _) {
        if (estado.alDia) return const SizedBox.shrink();
        final colores = Theme.of(context).colorScheme;
        final n = estado.pendientes;
        final porSubir = n == 0
            ? ''
            : '$n ${n == 1 ? 'cambio' : 'cambios'} por subir.';
        final (icono, titulo, detalle) = estado.sinConexion
            ? (
                Icons.cloud_off,
                'Sin conexión con el servidor',
                'Usas lo guardado en el teléfono. $porSubir'.trim(),
              )
            : estado.error != null
            ? (
                Icons.error_outline,
                'El servidor rechazó un cambio',
                '${estado.error}',
              )
            : (Icons.cloud_upload_outlined, 'Sincronizando', porSubir);
        return Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            color: colores.tertiaryContainer,
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Icon(icono, color: colores.onTertiaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: colores.onTertiaryContainer),
                      ),
                      if (detalle.isNotEmpty)
                        Text(
                          detalle,
                          style: TextStyle(color: colores.onTertiaryContainer),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: onReintentar,
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
