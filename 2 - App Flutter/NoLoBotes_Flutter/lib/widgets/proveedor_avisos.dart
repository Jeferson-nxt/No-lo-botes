import 'package:flutter/widgets.dart';

import '../servicios/controlador_avisos.dart';

/// InheritedNotifier: quien lee los avisos se reconstruye cuando cambian.
class ProveedorAvisos extends InheritedNotifier<ControladorAvisos> {
  const ProveedorAvisos({
    super.key,
    required ControladorAvisos controlador,
    required super.child,
  }) : super(notifier: controlador);

  static ControladorAvisos de(BuildContext context) {
    final proveedor = context
        .dependOnInheritedWidgetOfExactType<ProveedorAvisos>();
    assert(proveedor != null, 'Falta ProveedorAvisos sobre este widget');
    return proveedor!.notifier!;
  }
}
