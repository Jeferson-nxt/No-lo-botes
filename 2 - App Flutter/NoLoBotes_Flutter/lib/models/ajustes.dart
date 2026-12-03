/// Lo que la familia decide sobre cómo se ve y se ordena la app. Se guarda en
/// el teléfono, no en el servidor: es una preferencia de este aparato.
library;

/// Con qué criterio se lista el inventario.
enum OrdenInventario {
  /// Lo que vence antes va primero (regla RN-05).
  vencimiento('Vencimiento más cercano', 'Vencimiento', 'vencimiento'),

  /// Alfabético, para buscar algo concreto en una lista larga.
  nombre('Nombre del alimento', 'Nombre', 'nombre');

  final String etiqueta;

  /// Para el botón de dos opciones, donde no cabe la etiqueta entera.
  final String corta;

  /// Cómo se escribe en el almacén. Se fija aquí para que renombrar un valor
  /// del enum no deje ilegible lo que ya está guardado en los teléfonos.
  final String clave;

  const OrdenInventario(this.etiqueta, this.corta, this.clave);

  static OrdenInventario desdeClave(String? clave) {
    for (final orden in values) {
      if (orden.clave == clave) return orden;
    }
    return vencimiento;
  }
}

class Ajustes {
  final bool temaOscuro;
  final OrdenInventario orden;

  const Ajustes({
    this.temaOscuro = false,
    this.orden = OrdenInventario.vencimiento,
  });

  Ajustes copiar({bool? temaOscuro, OrdenInventario? orden}) => Ajustes(
    temaOscuro: temaOscuro ?? this.temaOscuro,
    orden: orden ?? this.orden,
  );

  @override
  bool operator ==(Object other) =>
      other is Ajustes &&
      other.temaOscuro == temaOscuro &&
      other.orden == orden;

  @override
  int get hashCode => Object.hash(temaOscuro, orden);
}
