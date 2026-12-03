import 'package:flutter/material.dart';

import '../models/alimento.dart';

void mostrarMensaje(BuildContext context, String texto) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));
}

String formatoFecha(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Día y hora, sin el año: para decir cuándo se guardó algo hace poco.
String fechaYHora(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Rojo para lo vencido, ámbar para lo que vence pronto, verde para lo demás.
Color colorEstado(EstadoVencimiento estado, ColorScheme colores) =>
    switch (estado) {
      EstadoVencimiento.vencido => colores.error,
      EstadoVencimiento.hoy || EstadoVencimiento.pronto => colores.tertiary,
      EstadoVencimiento.conTiempo => colores.primary,
    };

IconData iconoCategoria(int categoriaId) => switch (categoriaId) {
  1 => Icons.apple,
  2 => Icons.eco,
  3 => Icons.local_drink,
  4 => Icons.set_meal,
  5 => Icons.grain,
  _ => Icons.kitchen,
};
