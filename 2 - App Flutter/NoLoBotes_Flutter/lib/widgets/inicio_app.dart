import 'package:flutter/material.dart';

import 'estado_app.dart';
import 'proveedor_inventario.dart';
import 'proveedor_sesion.dart';

/// Recupera la sesión guardada. Con sesión, la app abre aunque el servidor no
/// responda (el inventario está en el teléfono); sin sesión hay que ingresar,
/// y eso sí necesita el servidor, así que se comprueba antes.
/// Conserva el Future en el estado para no repetir la consulta en cada build.
class InicioApp extends StatefulWidget {
  final Widget child;

  /// Permite a las pruebas simular espera, error y recuperación.
  final Future<void> Function()? inicializar;

  const InicioApp({super.key, required this.child, this.inicializar});

  @override
  State<InicioApp> createState() => _InicioAppState();
}

class _InicioAppState extends State<InicioApp> {
  Future<void>? inicio;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // El repositorio llega por InheritedWidget, que no está listo en initState.
    inicio ??= inicializar();
  }

  Future<void> inicializar() async {
    final propio = widget.inicializar;
    if (propio != null) return propio();
    final sesion = ProveedorSesion.de(context);
    final repositorio = ProveedorInventario.de(context);
    await sesion.restaurar();
    if (sesion.sesion == null) await repositorio.estado();
  }

  void reintentar() {
    // El Future se crea fuera de setState: su callback no debe devolver nada.
    final siguiente = inicializar();
    setState(() {
      inicio = siguiente;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: inicio,
    builder: (context, estado) {
      if (estado.connectionState != ConnectionState.done) {
        return const CargaApp(mensaje: 'Conectando con el servidor NoLoBotes…');
      }
      if (estado.hasError) {
        return ErrorApp(
          titulo: 'No se pudo abrir NoLoBotes',
          mensaje:
              '${estado.error}\nEnciende el servidor con «npm start» '
              'y vuelve a intentarlo.',
          onReintentar: reintentar,
        );
      }
      return widget.child;
    },
  );
}
