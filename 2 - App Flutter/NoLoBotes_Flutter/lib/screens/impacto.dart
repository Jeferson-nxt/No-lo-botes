import 'package:flutter/material.dart';

import '../models/alimento.dart';
import '../repositories/inventario.dart';
import '../widgets/estado_app.dart';
import '../widgets/proveedor_inventario.dart';
import 'comunes.dart';

/// Porcentaje aprovechado frente a desperdiciado (ODS 12.3), con los datos
/// de GET /movimientos y GET /impacto. Sin conexión, con los retiros guardados
/// en el teléfono.
class Impacto extends StatefulWidget {
  const Impacto({super.key});

  @override
  State<Impacto> createState() => _ImpactoState();
}

class _ImpactoState extends State<Impacto> {
  Future<DatosImpacto>? datos;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    datos ??= ProveedorInventario.de(context).impacto();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Impacto')),
    body: FutureBuilder(
      future: datos,
      builder: (context, estado) {
        if (estado.connectionState != ConnectionState.done) {
          return const CargaEnLinea(mensaje: 'Calculando tu impacto…');
        }
        if (estado.hasError) {
          return ErrorEnLinea(
            titulo: 'No se pudo calcular el impacto',
            mensaje: '${estado.error}',
            onReintentar: () {
              final siguiente = ProveedorInventario.de(context).impacto();
              setState(() {
                datos = siguiente;
              });
            },
          );
        }
        final (:resumen, :meses, :movimientos, :guardado) = estado.requireData;
        return _contenido(context, resumen, meses, movimientos, guardado);
      },
    ),
  );

  Widget _contenido(
    BuildContext context,
    ResumenImpacto resumen,
    List<ImpactoMensual> meses,
    List<Movimiento> movimientos,
    bool guardado,
  ) {
    final texto = Theme.of(context).textTheme;
    if (resumen.total == 0) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aún no hay retiros.\nCuando uses o retires un alimento, aquí verás '
            'cuánto aprovechaste.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (guardado)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Icon(Icons.cloud_off, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sin conexión: calculado con los retiros guardados en el '
                    'teléfono.',
                  ),
                ),
              ],
            ),
          ),
        Text('${resumen.porcentajeAprovechado} %', style: texto.displayMedium),
        const Text('de los retiros se aprovechó'),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: resumen.porcentajeAprovechado / 100,
          minHeight: 10,
          borderRadius: BorderRadius.circular(5),
        ),
        const SizedBox(height: 20),
        for (final d in Destino.values)
          ListTile(
            leading: Icon(
              d.aprovechado ? Icons.check_circle : Icons.delete_outline,
            ),
            title: Text(d.etiqueta),
            trailing: Text('${resumen.cantidad(d)}', style: texto.titleMedium),
          ),
        if (meses.isNotEmpty) ...[
          const Divider(height: 32),
          Text(
            guardado ? 'Por mes (teléfono)' : 'Por mes (servidor)',
            style: texto.titleMedium,
          ),
          for (final m in meses)
            ListTile(
              title: Text(m.mes),
              subtitle: Text('${m.retiros} retiros'),
              trailing: Text('${m.porcentajeAprovechado} %'),
            ),
        ],
        const Divider(height: 32),
        Text('Actividad de la familia', style: texto.titleMedium),
        for (final m in movimientos.take(30))
          ListTile(
            title: Text(m.nombreAlimento),
            subtitle: Text(
              '${m.perfil ?? 'Sin autor'} · '
              '${formatoCantidad(m.cantidad)} ${m.unidad} · '
              '${formatoFecha(m.fecha.toLocal())}',
            ),
            trailing: Text(m.destino.etiqueta),
          ),
      ],
    );
  }
}
