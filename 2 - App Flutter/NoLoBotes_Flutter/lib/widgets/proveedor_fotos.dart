import 'package:flutter/widgets.dart';

import '../servicios/fotos.dart';

/// Entrega a las pantallas de dónde sacar una foto: la cámara o la galería.
///
/// Va aparte del repositorio porque es una capacidad del aparato, no un dato.
/// Donde no exista (las pruebas, o un escritorio sin cámara) queda el
/// [SelectorNulo] y las pantallas sencillamente no ofrecen poner foto.
class ProveedorFotos extends InheritedWidget {
  final SelectorDeFotos selector;

  const ProveedorFotos({
    super.key,
    required this.selector,
    required super.child,
  });

  static SelectorDeFotos de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProveedorFotos>()?.selector ??
      const SelectorNulo();

  @override
  bool updateShouldNotify(ProveedorFotos anterior) =>
      selector != anterior.selector;
}
