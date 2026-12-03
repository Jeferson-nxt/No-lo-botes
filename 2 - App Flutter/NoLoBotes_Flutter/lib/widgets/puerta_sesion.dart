import 'package:flutter/material.dart';

import '../screens/ingreso.dart';
import '../screens/perfiles.dart';
import 'proveedor_sesion.dart';

/// Decide qué ver: ingreso sin sesión, selector sin perfil y la app con ambos.
class PuertaSesion extends StatelessWidget {
  final Widget child;
  const PuertaSesion({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final controlador = ProveedorSesion.de(context);
    if (controlador.sesion == null) {
      // Si la sesión vence dentro de otra pantalla, se regresa a la raíz.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          Navigator.of(context).popUntil((ruta) => ruta.isFirst);
        }
      });
      return const PantallaIngreso();
    }
    if (controlador.perfilActivo == null) return const PantallaPerfiles();
    return child;
  }
}
