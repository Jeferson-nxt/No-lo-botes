import 'package:flutter/material.dart';

import '../models/alimento.dart';
import '../models/validacion.dart';
import '../servicios/api_nolobotes.dart';
import '../widgets/proveedor_inventario.dart';
import 'comunes.dart';

/// Usar o retirar todo o una parte, indicando el destino (RN-07, RN-14).
class Retiro extends StatefulWidget {
  final Alimento alimento;
  const Retiro({super.key, required this.alimento});

  @override
  State<Retiro> createState() => _RetiroState();
}

class _RetiroState extends State<Retiro> {
  final formulario = GlobalKey<FormState>();
  late final TextEditingController cantidad;
  Destino destino = Destino.consumido;
  bool guardando = false;

  Alimento get alimento => widget.alimento;

  @override
  void initState() {
    super.initState();
    cantidad = TextEditingController(text: formatoCantidad(alimento.cantidad));
  }

  @override
  void dispose() {
    cantidad.dispose();
    super.dispose();
  }

  Future<void> confirmar() async {
    if (!formulario.currentState!.validate()) return;
    setState(() => guardando = true);
    try {
      final mensaje = await ProveedorInventario.de(context)
          .retirar(alimento, leerCantidad(cantidad.text)!, destino);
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
    final texto = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Usar / retirar')),
      body: Form(
        key: formulario,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(alimento.nombre, style: texto.headlineSmall),
            Text(
              'Disponible: ${formatoCantidad(alimento.cantidad)} ${alimento.unidad}'
              ' · ${alimento.estado(DateTime.now()).etiqueta}',
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: cantidad,
              decoration: InputDecoration(
                labelText: 'Cantidad a retirar',
                errorMaxLines: 2,
                suffixText: alimento.unidad,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (v) => validarRetiro(v, alimento.cantidad),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: const Text('Todo'),
                  onPressed: () =>
                      cantidad.text = formatoCantidad(alimento.cantidad),
                ),
                ActionChip(
                  label: const Text('La mitad'),
                  onPressed: () =>
                      cantidad.text = formatoCantidad(alimento.cantidad / 2),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('¿Qué pasó con el alimento?', style: texto.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final d in Destino.values)
                  ChoiceChip(
                    label: Text(d.etiqueta),
                    selected: destino == d,
                    showCheckmark: false,
                    avatar: Icon(
                      d.aprovechado ? Icons.check_circle : Icons.delete_outline,
                      size: 18,
                    ),
                    onSelected: (_) => setState(() => destino = d),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: guardando ? null : confirmar,
              icon: const Icon(Icons.done),
              label: Text(guardando ? 'Registrando…' : 'Confirmar retiro'),
            ),
          ],
        ),
      ),
    );
  }
}
