import 'package:flutter/widgets.dart';

import '../servicios/controlador_sesion.dart';

/// InheritedNotifier: quien lee la sesión se reconstruye cuando cambia.
class ProveedorSesion extends InheritedNotifier<ControladorSesion> {
  const ProveedorSesion({
    super.key,
    required ControladorSesion controlador,
    required super.child,
  }) : super(notifier: controlador);

  static ControladorSesion de(BuildContext context) {
    final proveedor = context
        .dependOnInheritedWidgetOfExactType<ProveedorSesion>();
    assert(proveedor != null, 'Falta ProveedorSesion sobre este widget');
    return proveedor!.notifier!;
  }
}
