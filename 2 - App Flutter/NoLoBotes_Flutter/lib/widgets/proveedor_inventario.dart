import 'package:flutter/widgets.dart';

import '../repositories/inventario.dart';

/// InheritedWidget: cualquier pantalla obtiene el repositorio con
/// ProveedorInventario.de(context), sin pasarlo de constructor en constructor.
class ProveedorInventario extends InheritedWidget {
  final RepositorioInventario repositorio;

  const ProveedorInventario({
    super.key,
    required this.repositorio,
    required super.child,
  });

  static RepositorioInventario de(BuildContext context) {
    final proveedor = context
        .dependOnInheritedWidgetOfExactType<ProveedorInventario>();
    assert(proveedor != null, 'Falta ProveedorInventario sobre este widget');
    return proveedor!.repositorio;
  }

  @override
  bool updateShouldNotify(ProveedorInventario anterior) =>
      repositorio != anterior.repositorio;
}
