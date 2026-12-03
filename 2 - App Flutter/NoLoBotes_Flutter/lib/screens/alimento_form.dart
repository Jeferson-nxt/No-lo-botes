import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/alimento.dart';
import '../models/validacion.dart';
import '../servicios/api_nolobotes.dart';
import '../servicios/fotos.dart';
import '../widgets/proveedor_fotos.dart';
import '../widgets/proveedor_inventario.dart';
import 'comunes.dart';

/// Registrar (alimento == null) o editar un alimento. Valida con Form antes
/// de enviar POST o PUT; el servidor vuelve a validar las mismas reglas.
class AlimentoForm extends StatefulWidget {
  final Alimento? alimento;
  const AlimentoForm({super.key, this.alimento});

  @override
  State<AlimentoForm> createState() => _AlimentoFormState();
}

class _AlimentoFormState extends State<AlimentoForm> {
  final formulario = GlobalKey<FormState>();
  late final TextEditingController nombre;
  late final TextEditingController cantidad;
  late int categoriaId;
  late String unidad;
  late String ubicacion;
  late DateTime ingreso;
  late DateTime vencimiento;
  String? errorFechas;
  bool guardando = false;

  /// Foto recién elegida, aún sin subir. Null mientras no se toque la foto.
  FotoElegida? fotoNueva;

  /// La persona quitó la foto que el alimento ya tenía.
  bool fotoQuitada = false;

  /// Tras el primer intento, los errores se actualizan mientras se escribe.
  bool intentado = false;

  bool get nuevo => widget.alimento == null;

  @override
  void initState() {
    super.initState();
    final a = widget.alimento;
    final hoy = soloFecha(DateTime.now());
    nombre = TextEditingController(text: a?.nombre ?? '');
    cantidad = TextEditingController(
      text: a == null ? '' : formatoCantidad(a.cantidad),
    );
    categoriaId = a?.categoriaId ?? 1;
    unidad = a?.unidad ?? Catalogo.unidades.first;
    ubicacion = a?.ubicacion ?? Catalogo.ubicaciones.first;
    ingreso = a?.fechaIngreso ?? hoy;
    vencimiento = a?.fechaVencimiento ?? hoy.add(const Duration(days: 7));
  }

  @override
  void dispose() {
    nombre.dispose();
    cantidad.dispose();
    super.dispose();
  }

  Future<void> elegirFecha({required bool esIngreso}) async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: esIngreso ? ingreso : vencimiento,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: esIngreso ? 'Fecha de ingreso' : 'Fecha de vencimiento',
    );
    if (elegida == null) return;
    setState(() {
      if (esIngreso) {
        ingreso = elegida;
      } else {
        vencimiento = elegida;
      }
      errorFechas = validarFechas(ingreso, vencimiento);
    });
  }

  /// Deja el alimento sin foto. Si ya tenía una guardada, se borrará al guardar.
  void quitarLaFoto() => setState(() {
    fotoNueva = null;
    fotoQuitada = true;
  });

  /// Pide la foto a la cámara o a la galería. Cancelar no cambia nada.
  Future<void> elegirFoto({required bool conCamara}) async {
    final selector = ProveedorFotos.de(context);
    try {
      final foto = conCamara
          ? await selector.tomarConCamara()
          : await selector.elegirDeGaleria();
      if (foto == null || !mounted) return;
      setState(() {
        fotoNueva = foto;
        fotoQuitada = false;
      });
    } catch (e) {
      // Permiso denegado o cámara no disponible: se dice y se sigue sin foto.
      if (mounted) mostrarMensaje(context, 'No se pudo abrir la foto: $e');
    }
  }

  Future<void> guardar() async {
    final camposValidos = formulario.currentState!.validate();
    setState(() {
      intentado = true;
      errorFechas = validarFechas(ingreso, vencimiento);
    });
    if (!camposValidos || errorFechas != null) return;

    final alimento = Alimento(
      id: widget.alimento?.id ?? generarId(),
      categoriaId: categoriaId,
      nombre: nombre.text.trim(),
      cantidad: leerCantidad(cantidad.text)!,
      unidad: unidad,
      ubicacion: ubicacion,
      fechaIngreso: ingreso,
      fechaVencimiento: vencimiento,
      // Se conserva para que el repositorio sepa si hay una foto que quitar.
      tieneFoto: widget.alimento?.tieneFoto ?? false,
    );
    setState(() => guardando = true);
    try {
      final mensaje = await ProveedorInventario.de(context).guardar(
        alimento,
        nuevo: nuevo,
        foto: fotoNueva,
        quitarFoto: fotoQuitada,
      );
      if (mounted) Navigator.pop(context, mensaje);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => guardando = false);
        mostrarMensaje(context, e.mensaje);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(nuevo ? 'Registrar alimento' : 'Editar alimento'),
      ),
      body: Form(
        key: formulario,
        autovalidateMode: intentado
            ? AutovalidateMode.onUserInteraction
            : AutovalidateMode.disabled,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _seccionDeFoto(context),
            TextFormField(
              controller: nombre,
              decoration: const InputDecoration(labelText: 'Nombre'),
              textCapitalization: TextCapitalization.sentences,
              maxLength: 80,
              validator: validarNombre,
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: cantidad,
                    decoration: const InputDecoration(
                      labelText: 'Cantidad',
                      errorMaxLines: 3,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: validarCantidad,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: unidad,
                    decoration: const InputDecoration(labelText: 'Unidad'),
                    items: [
                      for (final u in Catalogo.unidades)
                        DropdownMenuItem(value: u, child: Text(u)),
                    ],
                    onChanged: (v) => setState(() => unidad = v!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: categoriaId,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                for (final c in Catalogo.categorias)
                  DropdownMenuItem(value: c.id, child: Text(c.nombre)),
              ],
              onChanged: (v) => setState(() => categoriaId = v!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: ubicacion,
              decoration: const InputDecoration(labelText: 'Ubicación'),
              items: [
                for (final u in Catalogo.ubicaciones)
                  DropdownMenuItem(value: u, child: Text(u)),
              ],
              onChanged: (v) => setState(() => ubicacion = v!),
            ),
            const SizedBox(height: 16),
            _CampoFecha(
              etiqueta: 'Ingreso',
              fecha: ingreso,
              onTap: () => elegirFecha(esIngreso: true),
            ),
            const SizedBox(height: 8),
            _CampoFecha(
              etiqueta: 'Vencimiento',
              fecha: vencimiento,
              onTap: () => elegirFecha(esIngreso: false),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final dias in const [1, 3, 7, 30])
                  ActionChip(
                    label: Text('+$dias ${dias == 1 ? 'día' : 'días'}'),
                    onPressed: () => setState(() {
                      vencimiento = ingreso.add(Duration(days: dias));
                      errorFechas = null;
                    }),
                  ),
              ],
            ),
            if (errorFechas != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  errorFechas!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: guardando ? null : guardar,
              icon: guardando
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: Text(guardando ? 'Guardando…' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Muestra la foto del alimento y los botones para ponerla, cambiarla o quitarla.
/// Si el aparato no tiene cámara ni galería, no ocupa espacio.
extension _Foto on _AlimentoFormState {
  Widget _seccionDeFoto(BuildContext context) {
    if (!ProveedorFotos.de(context).disponible) return const SizedBox.shrink();
    final anterior = widget.alimento;
    final hayAnterior = (anterior?.tieneFoto ?? false) && !fotoQuitada;
    final hayAlguna = fotoNueva != null || hayAnterior;

    Widget vista;
    if (fotoNueva != null) {
      vista = Image.memory(
        Uint8List.fromList(fotoNueva!.bytes),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        // Un archivo que no sea imagen de verdad no debe romper el formulario.
        errorBuilder: (_, _, _) => const _SinFoto(),
      );
    } else if (hayAnterior) {
      final fotos = ProveedorInventario.de(context).fotos;
      final direccion = fotos.direccion(
        anterior!.id,
        version: anterior.fotoActualizadaEn,
      );
      vista = direccion == null
          ? const _SinFoto()
          : Image.network(
              direccion.toString(),
              headers: fotos.encabezados,
              fit: BoxFit.cover,
              // Sin servidor o sin permiso: se cae al marcador, nunca a un error rojo.
              errorBuilder: (_, _, _) => const _SinFoto(),
            );
    } else {
      vista = const _SinFoto();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(aspectRatio: 16 / 9, child: vista),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: guardando
                  ? null
                  : () => elegirFoto(conCamara: true),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(hayAlguna ? 'Cambiar foto' : 'Tomar foto'),
            ),
            OutlinedButton.icon(
              onPressed: guardando
                  ? null
                  : () => elegirFoto(conCamara: false),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Galería'),
            ),
            if (hayAlguna)
              TextButton.icon(
                onPressed: guardando ? null : quitarLaFoto,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Quitar'),
              ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _SinFoto extends StatelessWidget {
  const _SinFoto();

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return Container(
      color: colores.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_a_photo_outlined, size: 32, color: colores.outline),
          const SizedBox(height: 4),
          Text(
            'Sin foto',
            style: TextStyle(color: colores.outline),
          ),
        ],
      ),
    );
  }
}

class _CampoFecha extends StatelessWidget {
  final String etiqueta;
  final DateTime fecha;
  final VoidCallback onTap;
  const _CampoFecha({
    required this.etiqueta,
    required this.fecha,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(4),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: etiqueta,
        suffixIcon: const Icon(Icons.calendar_month),
      ),
      child: Text(formatoFecha(fecha)),
    ),
  );
}
