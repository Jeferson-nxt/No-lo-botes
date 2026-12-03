import 'package:flutter/widgets.dart';

import '../repositories/recetas.dart';

/// InheritedWidget: la pantalla de recetas obtiene su repositorio con
/// ProveedorRecetas.de(context), igual que el inventario.
class ProveedorRecetas extends InheritedWidget {
  final RepositorioRecetas repositorio;

  const ProveedorRecetas({
    super.key,
    required this.repositorio,
    required super.child,
  });

  static RepositorioRecetas de(BuildContext context) {
    final proveedor = context
        .dependOnInheritedWidgetOfExactType<ProveedorRecetas>();
    assert(proveedor != null, 'Falta ProveedorRecetas sobre este widget');
    return proveedor!.repositorio;
  }

  @override
  bool updateShouldNotify(ProveedorRecetas anterior) =>
      repositorio != anterior.repositorio;
}
