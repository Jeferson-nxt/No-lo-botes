import 'package:flutter/material.dart';

import '../screens/ajustes.dart';
import '../screens/impacto.dart';
import '../screens/inventario.dart';
import '../screens/recetas.dart';

/// Las cuatro pantallas principales con la barra de abajo, como en la app
/// Kotlin: Inventario, Recetas, Impacto y Ajustes.
///
/// Cada pestaña se construye la primera vez que se abre y luego se conserva,
/// así volver a ella no repite la consulta al servidor ni pierde lo escrito.
class CascaraPrincipal extends StatefulWidget {
  const CascaraPrincipal({super.key});

  @override
  State<CascaraPrincipal> createState() => _CascaraPrincipalState();
}

class _CascaraPrincipalState extends State<CascaraPrincipal> {
  static const _destinos = [
    NavigationDestination(
      icon: Icon(Icons.kitchen_outlined),
      selectedIcon: Icon(Icons.kitchen),
      label: 'Inventario',
    ),
    NavigationDestination(
      icon: Icon(Icons.restaurant_menu_outlined),
      selectedIcon: Icon(Icons.restaurant_menu),
      label: 'Recetas',
    ),
    NavigationDestination(
      icon: Icon(Icons.insights_outlined),
      selectedIcon: Icon(Icons.insights),
      label: 'Impacto',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: 'Ajustes',
    ),
  ];

  int _pestana = 0;

  /// Pestañas ya abiertas. El inventario está desde el principio porque es con
  /// la que arranca la app.
  final _abiertas = <int>{0};

  Widget _pantalla(int indice) => switch (indice) {
    0 => const Inventario(),
    1 => const PantallaRecetas(),
    2 => const Impacto(),
    _ => const PantallaAjustes(),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _pestana,
      children: [
        for (var i = 0; i < _destinos.length; i++)
          if (_abiertas.contains(i)) _pantalla(i) else const SizedBox.shrink(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _pestana,
      onDestinationSelected: (indice) => setState(() {
        _pestana = indice;
        _abiertas.add(indice);
      }),
      destinations: _destinos,
    ),
  );
}
