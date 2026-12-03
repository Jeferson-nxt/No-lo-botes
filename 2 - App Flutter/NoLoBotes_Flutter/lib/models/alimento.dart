/// Modelos del inventario. Los nombres de los campos JSON son los del
/// contrato del servidor NoLoBotes (NoLoBotes_Servidor/CONTRATO_API.md).
library;

class Categoria {
  final int id;
  final String nombre;
  const Categoria(this.id, this.nombre);
}

/// Catálogos cerrados: los mismos que valida el servidor.
abstract final class Catalogo {
  static const categorias = [
    Categoria(1, 'Frutas'),
    Categoria(2, 'Verduras'),
    Categoria(3, 'Lácteos'),
    Categoria(4, 'Carnes'),
    Categoria(5, 'Granos'),
    Categoria(6, 'Otros'),
  ];
  static const unidades = ['unidad', 'kg', 'g', 'L', 'ml'];
  static const ubicaciones = ['Despensa', 'Refrigerador', 'Congelador'];

  static String nombreCategoria(int id) {
    for (final c in categorias) {
      if (c.id == id) return c.nombre;
    }
    return 'Otros';
  }
}

enum EstadoVencimiento {
  vencido('Fecha vencida'),
  hoy('Vence hoy'),
  pronto('Vence pronto'),
  conTiempo('Con tiempo');

  final String etiqueta;
  const EstadoVencimiento(this.etiqueta);

  bool get urgente => this != conTiempo;
}

class Alimento {
  final String id;
  final int categoriaId;
  final String nombre;
  final double cantidad;
  final String unidad;
  final String ubicacion;
  final DateTime fechaIngreso;
  final DateTime fechaVencimiento;
  final bool activo;

  /// Integrante que lo registró. Null en los registros anteriores a las cuentas.
  final String? registradoPor;

  /// Si la familia le tomó una foto (RF-41). La imagen no viaja en el listado:
  /// se pide aparte a GET /alimentos/{id}/foto cuando hay que mostrarla.
  final bool tieneFoto;

  /// Cuándo se guardó la foto por última vez. Sirve para que, al reemplazarla,
  /// el teléfono no siga mostrando la anterior desde su caché.
  final DateTime? fotoActualizadaEn;

  /// Cambio guardado en el teléfono que todavía no llega al servidor
  /// (offline-first). No viaja en el JSON: lo pone el repositorio.
  final bool porSubir;

  const Alimento({
    required this.id,
    required this.categoriaId,
    required this.nombre,
    required this.cantidad,
    required this.unidad,
    required this.ubicacion,
    required this.fechaIngreso,
    required this.fechaVencimiento,
    this.activo = true,
    this.registradoPor,
    this.tieneFoto = false,
    this.fotoActualizadaEn,
    this.porSubir = false,
  });

  String get categoria => Catalogo.nombreCategoria(categoriaId);

  factory Alimento.fromJson(Map<String, dynamic> json) => Alimento(
    id: json['id'] as String,
    categoriaId: (json['categoriaId'] as num).toInt(),
    nombre: json['nombre'] as String,
    cantidad: leerNumero(json['cantidad']),
    unidad: json['unidad'] as String,
    ubicacion: json['ubicacion'] as String,
    fechaIngreso: leerFecha(json['fechaIngreso'] as String),
    fechaVencimiento: leerFecha(json['fechaVencimiento'] as String),
    activo: json['activo'] as bool? ?? true,
    registradoPor: json['registradoPor'] as String?,
    // Un servidor anterior a las fotos no manda estos campos: se asume que no hay.
    tieneFoto: json['tieneFoto'] as bool? ?? false,
    fotoActualizadaEn: switch (json['fotoActualizadaEn']) {
      final String texto => DateTime.tryParse(texto),
      _ => null,
    },
  );

  /// Cuerpo de POST. El PUT envía lo mismo sin el id, que va en la ruta.
  Map<String, dynamic> toJson({bool conId = true, String? perfilId}) => {
    if (conId) 'id': id,
    'perfilId': ?perfilId,
    'categoriaId': categoriaId,
    'nombre': nombre,
    'cantidad': cantidad,
    'unidad': unidad,
    'ubicacion': ubicacion,
    'fechaIngreso': fechaTexto(fechaIngreso),
    'fechaVencimiento': fechaTexto(fechaVencimiento),
    'activo': activo,
  };

  Alimento copyWith({
    double? cantidad,
    bool? activo,
    bool? tieneFoto,
    DateTime? fotoActualizadaEn,
    String? registradoPor,
    bool? porSubir,
  }) => Alimento(
    id: id,
    categoriaId: categoriaId,
    nombre: nombre,
    cantidad: cantidad ?? this.cantidad,
    unidad: unidad,
    ubicacion: ubicacion,
    fechaIngreso: fechaIngreso,
    fechaVencimiento: fechaVencimiento,
    activo: activo ?? this.activo,
    registradoPor: registradoPor ?? this.registradoPor,
    tieneFoto: tieneFoto ?? this.tieneFoto,
    fotoActualizadaEn: fotoActualizadaEn ?? this.fotoActualizadaEn,
    porSubir: porSubir ?? this.porSubir,
  );

  /// RN-05: vencido, hoy, en las próximas 48 h o con tiempo.
  EstadoVencimiento estado(DateTime hoy) {
    final dia = soloFecha(hoy);
    final vence = soloFecha(fechaVencimiento);
    if (vence.isBefore(dia)) return EstadoVencimiento.vencido;
    if (vence == dia) return EstadoVencimiento.hoy;
    if (!vence.isAfter(dia.add(const Duration(days: 2)))) {
      return EstadoVencimiento.pronto;
    }
    return EstadoVencimiento.conTiempo;
  }
}

/// Destinos de un retiro. Solo «Desperdiciado» cuenta como pérdida (ODS 12.3).
enum Destino {
  consumido('CONSUMIDO', 'Consumido', true),
  usado('USADO', 'Usado en receta', true),
  regalado('REGALADO', 'Regalado / donado', true),
  desperdiciado('DESPERDICIADO', 'Desperdiciado', false);

  final String codigo;
  final String etiqueta;
  final bool aprovechado;
  const Destino(this.codigo, this.etiqueta, this.aprovechado);

  static Destino desdeCodigo(String codigo) =>
      values.firstWhere((d) => d.codigo == codigo, orElse: () => consumido);
}

class Movimiento {
  final String id;
  final String alimentoId;
  final String nombreAlimento;
  final double cantidad;
  final String unidad;
  final Destino destino;
  final DateTime fecha;
  final String? perfilId;

  /// Integrante que lo retiró. Null en los retiros anteriores a las cuentas.
  final String? perfil;

  const Movimiento({
    required this.id,
    required this.alimentoId,
    required this.nombreAlimento,
    required this.cantidad,
    required this.unidad,
    required this.destino,
    required this.fecha,
    this.perfilId,
    this.perfil,
  });

  factory Movimiento.fromJson(Map<String, dynamic> json) => Movimiento(
    id: json['id'] as String,
    alimentoId: json['alimentoId'] as String,
    nombreAlimento: json['nombreAlimento'] as String,
    cantidad: leerNumero(json['cantidad']),
    unidad: json['unidad'] as String,
    destino: Destino.desdeCodigo(json['destino'] as String),
    fecha: DateTime.parse(json['fecha'] as String),
    perfilId: json['perfilId'] as String?,
    perfil: json['perfil'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (perfilId != null) 'perfilId': perfilId,
    'alimentoId': alimentoId,
    'nombreAlimento': nombreAlimento,
    'cantidad': cantidad,
    'unidad': unidad,
    'destino': destino.codigo,
    'fecha': fecha.toUtc().toIso8601String(),
  };
}

/// Resumen para la pantalla Impacto: cuánto se aprovechó y cuánto se perdió.
class ResumenImpacto {
  final int total;
  final Map<Destino, int> porDestino;
  const ResumenImpacto(this.total, this.porDestino);

  factory ResumenImpacto.de(List<Movimiento> movimientos) {
    final conteo = <Destino, int>{};
    for (final m in movimientos) {
      conteo[m.destino] = (conteo[m.destino] ?? 0) + 1;
    }
    return ResumenImpacto(movimientos.length, conteo);
  }

  int cantidad(Destino d) => porDestino[d] ?? 0;
  int get desperdiciados => cantidad(Destino.desperdiciado);
  int get aprovechados => total - desperdiciados;
  int get porcentajeAprovechado =>
      total == 0 ? 0 : (aprovechados * 100 / total).round();
}

/// Fila de GET /api/impacto (vista v_impacto_mensual).
class ImpactoMensual {
  final String mes;
  final int retiros;
  final int porcentajeAprovechado;
  const ImpactoMensual(this.mes, this.retiros, this.porcentajeAprovechado);

  factory ImpactoMensual.fromJson(Map<String, dynamic> json) => ImpactoMensual(
    json['mes'] as String,
    leerNumero(json['retiros']).round(),
    leerNumero(json['porcentajeAprovechado']).round(),
  );
}

/// PostgreSQL entrega NUMERIC como número, pero se acepta texto por seguridad.
double leerNumero(Object? valor) => switch (valor) {
  num n => n.toDouble(),
  String s => double.parse(s),
  _ => throw const FormatException('Número no válido'),
};

DateTime soloFecha(DateTime d) => DateTime(d.year, d.month, d.day);

/// «AAAA-MM-DD» en hora local, sin correr el día por la zona horaria.
DateTime leerFecha(String texto) {
  final partes = texto.substring(0, 10).split('-').map(int.parse).toList();
  return DateTime(partes[0], partes[1], partes[2]);
}

String fechaTexto(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Cantidades sin ceros sobrantes: 2.0 → «2», 1.50 → «1.5».
String formatoCantidad(double valor) {
  final texto = valor.toStringAsFixed(2);
  return texto.contains('.')
      ? texto.replaceFirst(RegExp(r'\.?0+$'), '')
      : texto;
}
