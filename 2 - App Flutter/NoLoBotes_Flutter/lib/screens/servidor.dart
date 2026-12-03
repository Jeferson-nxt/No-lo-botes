import 'package:flutter/material.dart';

import '../servicios/api_nolobotes.dart';
import '../widgets/estado_app.dart';
import '../widgets/proveedor_inventario.dart';

/// Estado del servidor NoLoBotes y de PostgreSQL (GET /api/estado).
class PantallaServidor extends StatefulWidget {
  const PantallaServidor({super.key});

  @override
  State<PantallaServidor> createState() => _PantallaServidorState();
}

class _PantallaServidorState extends State<PantallaServidor> {
  Future<EstadoServidor>? consulta;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    consulta ??= ProveedorInventario.de(context).estado();
  }

  void consultar() {
    final siguiente = ProveedorInventario.de(context).estado();
    setState(() {
      consulta = siguiente;
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = ProveedorInventario.de(context).api.base.toString();
    return Scaffold(
      appBar: AppBar(title: const Text('Servidor NoLoBotes')),
      body: FutureBuilder<EstadoServidor>(
        future: consulta,
        builder: (context, estado) {
          if (estado.connectionState != ConnectionState.done) {
            return const CargaEnLinea(mensaje: 'Consultando el servidor…');
          }
          if (estado.hasError) {
            return ErrorEnLinea(
              titulo: 'Servidor no disponible',
              mensaje: '${estado.error}\n$url',
              onReintentar: consultar,
            );
          }
          final s = estado.requireData;
          return ListView(
            padding: const EdgeInsets.all(8),
            children: [
              ListTile(
                leading: const Icon(Icons.check_circle),
                title: Text(s.servicio),
                subtitle: Text('Versión ${s.version}'),
              ),
              ListTile(
                leading: const Icon(Icons.storage),
                title: const Text('PostgreSQL'),
                subtitle: Text(s.baseDeDatos),
              ),
              ListTile(
                leading: const Icon(Icons.kitchen),
                title: const Text('Alimentos activos'),
                subtitle: Text('${s.alimentosActivos}'),
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Dirección'),
                subtitle: Text(url),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: OutlinedButton.icon(
                  onPressed: consultar,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Volver a consultar'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
