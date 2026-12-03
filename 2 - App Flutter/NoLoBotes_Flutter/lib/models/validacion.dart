/// Reglas del formulario y del retiro, trasladadas de FoodValidator.kt y
/// ConsumptionRule.kt de la app Kotlin. Devuelven el mensaje de error o null.
library;

import 'dart:math';

double? leerCantidad(String? texto) {
  final valor = double.tryParse((texto ?? '').trim().replaceAll(',', '.'));
  return valor != null && valor.isFinite ? valor : null;
}

String? validarNombre(String? texto) {
  final nombre = (texto ?? '').trim();
  if (nombre.isEmpty) return 'Escribe el nombre del alimento.';
  if (nombre.length > 80) return 'El nombre debe tener hasta 80 caracteres.';
  return null;
}

/// RN-02: la cantidad registrada debe ser mayor que cero.
String? validarCantidad(String? texto) {
  final valor = leerCantidad(texto);
  if (valor == null || valor <= 0) {
    return 'La cantidad debe ser un número mayor que cero.';
  }
  return null;
}

/// RN-03: el vencimiento no puede ser anterior al ingreso.
String? validarFechas(DateTime ingreso, DateTime vencimiento) =>
    vencimiento.isBefore(ingreso)
    ? 'El vencimiento no puede ser anterior al ingreso.'
    : null;

/// RN-14: un retiro debe ser mayor que cero y no superar lo disponible.
String? validarRetiro(String? texto, double disponible) {
  final valor = leerCantidad(texto);
  if (valor == null || valor <= 0) {
    return 'La cantidad debe ser mayor que cero.';
  }
  if (valor > disponible + 1e-9) {
    return 'Solo tienes ${_corto(disponible)} disponible.';
  }
  return null;
}

/// Lo que queda tras retirar, redondeado a 3 decimales como el servidor.
double restante(double disponible, double retirado) =>
    max(0, ((disponible - retirado) * 1000).round() / 1000);

String _corto(double v) {
  final t = v.toStringAsFixed(2);
  return t.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Identificador UUID v4: lo genera el teléfono, como en la app Kotlin.
String generarId([Random? azar]) {
  final r = azar ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}
