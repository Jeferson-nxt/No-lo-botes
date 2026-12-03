import 'package:flutter/widgets.dart';

import '../servicios/controlador_ajustes.dart';

/// InheritedNotifier: quien lee los ajustes se reconstruye cuando cambian.
class ProveedorAjustes extends InheritedNotifier<ControladorAjustes> {
  const ProveedorAjustes({
    super.key,
    required ControladorAjustes controlador,
    required super.child,
  }) : super(notifier: controlador);

  static ControladorAjustes de(BuildContext context) {
    final proveedor = context
        .dependOnInheritedWidgetOfExactType<ProveedorAjustes>();
    assert(proveedor != null, 'Falta ProveedorAjustes sobre este widget');
    return proveedor!.notifier!;
  }
}
