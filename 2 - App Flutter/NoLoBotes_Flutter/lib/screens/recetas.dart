import 'package:flutter/material.dart';

import '../app/rutas_app.dart';
import '../models/alimento.dart';
import '../models/receta.dart';
import '../repositories/recetas.dart';
import '../widgets/proveedor_inventario.dart';
import '../widgets/proveedor_recetas.dart';
import 'comunes.dart';

/// «¿Qué cocino con esto?»: busca recetas por ingrediente en TheMealDB y
/// propone empezar por lo que vence antes (PB-05).
class PantallaRecetas extends StatefulWidget {
  /// Ingrediente con el que abrir ya buscando, al llegar desde un alimento.
  final String? ingrediente;

  const PantallaRecetas({super.key, this.ingrediente});

  @override
  State<PantallaRecetas> createState() => _PantallaRecetasState();
}

class _PantallaRecetasState extends State<PantallaRecetas> {
  late final TextEditingController _texto = TextEditingController(
    text: widget.ingrediente ?? '',
  );
  Stream<List<Alimento>>? _inventario;

  ResultadoRecetas? _resultado;
  bool _buscando = false;

  /// Si ya se buscó algo: distingue «todavía no has buscado» de «sin recetas».
  bool _buscado = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inventario == null) {
      _inventario = ProveedorInventario.de(context).alimentos;
      if (_texto.text.trim().isNotEmpty) buscar();
    }
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> buscar() async {
    if (_buscando) return;
    final repositorio = ProveedorRecetas.de(context);
    setState(() => _buscando = true);
    final resultado = await repositorio.buscar(_texto.text);
    if (!mounted) return;
    setState(() {
      _resultado = resultado;
      _buscando = false;
      _buscado = true;
    });
  }

  void sugerencia(String nombre) {
    _texto.text = nombre;
    buscar();
  }

  Future<void> abrir(Receta receta) =>
      Navigator.pushNamed(context, RutasApp.receta, arguments: receta);

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final resultado = _resultado;
    return Scaffold(
      appBar: AppBar(title: const Text('Recetas')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text('¿Qué cocino con esto?', style: textos.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Busca recetas con lo que tienes, empezando por lo que vence antes.',
            style: textos.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _texto,
            enabled: !_buscando,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => buscar(),
            decoration: const InputDecoration(
              labelText: 'Ingrediente',
              hintText: 'Por ejemplo: pollo, tomate, arroz',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          _Sugerencias(inventario: _inventario, onElegir: sugerencia),
          FilledButton(
            onPressed: _buscando ? null : buscar,
            child: Text(_buscando ? 'Buscando…' : 'Buscar recetas'),
          ),
          const SizedBox(height: 12),
          if (_buscando) const LinearProgressIndicator(),

          switch (resultado) {
            null => const SizedBox.shrink(),
            RecetasFallidas(:final mensaje) => _Tarjeta(
              icono: Icons.cloud_off,
              texto: mensaje,
              deError: true,
              onReintentar: _buscando ? null : buscar,
            ),
            RecetasEncontradas(:final recetas, :final origen, :final guardadaEn)
                when recetas.isEmpty =>
              _Tarjeta(
                icono: Icons.search_off,
                texto:
                    'Sin recetas para «${_texto.text.trim()}». Prueba con el '
                    'ingrediente principal: «pollo» en vez de «pechuga '
                    'deshuesada».',
                // Una búsqueda vacía guardada se avisa igual, para no hacerla
                // pasar por la respuesta de ahora.
                nota: origen == OrigenDato.guardado && guardadaEn != null
                    ? 'Guardado el ${fechaYHora(guardadaEn)}'
                    : null,
              ),
            final RecetasEncontradas encontradas => _Resultados(
              resultado: encontradas,
              onAbrir: abrir,
            ),
          },

          if (_buscado && resultado is RecetasEncontradas) ...[
            const SizedBox(height: 24),
            Text(
              'Las recetas son de TheMealDB y están en inglés. Tu inventario no '
              'se envía: solo viaja el ingrediente que buscas.',
              style: textos.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

/// Lo que vence antes, como atajo para buscar. Hasta ocho, sin repetir.
class _Sugerencias extends StatelessWidget {
  final Stream<List<Alimento>>? inventario;
  final void Function(String) onElegir;

  const _Sugerencias({required this.inventario, required this.onElegir});

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Alimento>>(
    stream: inventario,
    builder: (context, estado) {
      // Un error del inventario no tiene por qué estropear las recetas: la
      // pantalla se queda sin atajos y la búsqueda sigue funcionando.
      final lista = estado.data;
      if (lista == null || lista.isEmpty) return const SizedBox.shrink();
      final hoy = DateTime.now();
      final nombres = <String>[];
      for (final alimento in lista) {
        if (!alimento.activo) continue;
        if (alimento.estado(hoy) == EstadoVencimiento.vencido) continue;
        final nombre = alimento.nombre.trim();
        if (nombre.isEmpty) continue;
        if (nombres.any((n) => n.toLowerCase() == nombre.toLowerCase())) {
          continue;
        }
        nombres.add(nombre);
        if (nombres.length == 8) break;
      }
      if (nombres.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'De tu inventario',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final nombre in nombres)
                ActionChip(
                  label: Text(nombre),
                  onPressed: () => onElegir(nombre),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      );
    },
  );
}

class _Resultados extends StatelessWidget {
  final RecetasEncontradas resultado;
  final void Function(Receta) onAbrir;

  const _Resultados({required this.resultado, required this.onAbrir});

  @override
  Widget build(BuildContext context) {
    final guardadaEn = resultado.guardadaEn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (resultado.origen == OrigenDato.guardado)
          _Tarjeta(
            icono: Icons.save_outlined,
            texto:
                'Sin conexión con el servicio: esta es la última búsqueda '
                'guardada en el teléfono'
                '${guardadaEn == null ? '' : ' (${fechaYHora(guardadaEn)})'}.',
          ),
        const SizedBox(height: 8),
        Text(
          '${resultado.recetas.length} recetas · se buscó '
          '«${resultado.termino.replaceAll('_', ' ')}»',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        for (final receta in resultado.recetas)
          Card(
            child: ListTile(
              onTap: () => onAbrir(receta),
              leading: _Miniatura(imagen: receta.imagen),
              title: Text(receta.titulo),
              subtitle: receta.region == null ? null : Text(receta.region!),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
      ],
    );
  }
}

/// Detalle de una receta: con qué se hace y cómo se prepara.
class PantallaDetalleReceta extends StatefulWidget {
  final Receta receta;
  const PantallaDetalleReceta({super.key, required this.receta});

  @override
  State<PantallaDetalleReceta> createState() => _PantallaDetalleRecetaState();
}

class _PantallaDetalleRecetaState extends State<PantallaDetalleReceta> {
  ResultadoDetalle? _resultado;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_resultado == null) cargar();
  }

  Future<void> cargar() async {
    final repositorio = ProveedorRecetas.de(context);
    setState(() => _resultado = null);
    final resultado = await repositorio.detalle(widget.receta.id);
    if (mounted) setState(() => _resultado = resultado);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.receta.titulo)),
      body: switch (_resultado) {
        null => const CargaEnLineaReceta(),
        DetalleFallido(:final mensaje) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Tarjeta(
              icono: Icons.cloud_off,
              texto: mensaje,
              deError: true,
              onReintentar: cargar,
            ),
          ],
        ),
        DetalleEncontrado(:final detalle, :final origen) => ListView(
          key: const Key('lista-receta'),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (detalle.imagen != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: _Imagen(
                    direccion: detalle.imagen!,
                    descripcion: 'Foto de ${detalle.titulo}',
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(detalle.titulo, style: textos.headlineSmall),
            const SizedBox(height: 4),
            Text(
              [
                detalle.categoria,
                detalle.region,
              ].whereType<String>().join(' · '),
              style: textos.bodyMedium,
            ),
            if (origen == OrigenDato.guardado) ...[
              const SizedBox(height: 12),
              const _Tarjeta(
                icono: Icons.offline_pin_outlined,
                texto:
                    'Guardada en tu teléfono: se puede abrir sin Internet.',
              ),
            ],
            const SizedBox(height: 24),
            Text(
              'Ingredientes (${detalle.ingredientes.length})',
              style: textos.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final ingrediente in detalle.ingredientes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text('• ${ingrediente.nombre}')),
                    if (ingrediente.medida.isNotEmpty)
                      Text(ingrediente.medida, style: textos.bodySmall),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            Text('Preparación', style: textos.titleMedium),
            const SizedBox(height: 8),
            Text(
              detalle.preparacion.isEmpty
                  ? 'Esta receta no trae los pasos de preparación.'
                  : detalle.preparacion,
            ),
            if (detalle.fuente != null) ...[
              const SizedBox(height: 16),
              Text('Fuente: ${detalle.fuente}', style: textos.bodySmall),
            ],
          ],
        ),
      },
    );
  }
}

class CargaEnLineaReceta extends StatelessWidget {
  const CargaEnLineaReceta({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(semanticsLabel: 'Abriendo la receta…'),
        SizedBox(height: 20),
        Text('Abriendo la receta…'),
      ],
    ),
  );
}

/// Aviso en tarjeta: informa, explica un error o muestra de dónde salió el dato.
class _Tarjeta extends StatelessWidget {
  final IconData icono;
  final String texto;
  final String? nota;
  final bool deError;
  final VoidCallback? onReintentar;

  const _Tarjeta({
    required this.icono,
    required this.texto,
    this.nota,
    this.deError = false,
    this.onReintentar,
  });

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    final fondo = deError ? colores.errorContainer : colores.surfaceContainer;
    final frente = deError ? colores.onErrorContainer : colores.onSurface;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: fondo,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: frente),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(texto, style: TextStyle(color: frente)),
                  if (nota != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        nota!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: frente,
                        ),
                      ),
                    ),
                  if (onReintentar != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: onReintentar,
                        child: const Text('Reintentar'),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Miniatura extends StatelessWidget {
  final String? imagen;
  const _Miniatura({required this.imagen});

  @override
  Widget build(BuildContext context) {
    if (imagen == null) {
      return const CircleAvatar(child: Icon(Icons.restaurant_menu));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 56,
        height: 56,
        // TheMealDB sirve una versión reducida añadiendo /small: pesa mucho
        // menos y es de sobra para una miniatura.
        child: _Imagen(direccion: '$imagen/small', descripcion: null),
      ),
    );
  }
}

/// Imagen de la red que no rompe la pantalla si no llega: sin conexión, o con
/// una dirección caída, deja un icono en su lugar.
class _Imagen extends StatelessWidget {
  final String direccion;
  final String? descripcion;

  const _Imagen({required this.direccion, required this.descripcion});

  @override
  Widget build(BuildContext context) => Image.network(
    direccion,
    fit: BoxFit.cover,
    semanticLabel: descripcion,
    errorBuilder: (context, _, _) => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.restaurant_menu)),
    ),
    loadingBuilder: (context, hijo, progreso) => progreso == null
        ? hijo
        : ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
  );
}
