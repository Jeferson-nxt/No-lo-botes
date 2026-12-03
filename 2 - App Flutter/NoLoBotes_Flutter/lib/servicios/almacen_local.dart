/// Copia del inventario guardada en el teléfono (offline-first), al estilo de
/// Room en la app Kotlin: la app lee y escribe aquí primero y después sube los
/// cambios al servidor. Si no hay conexión, el inventario se sigue usando.
library;

import 'package:sqflite/sqflite.dart';

import '../models/alimento.dart';

/// Qué le falta hacer al servidor con un alimento guardado en el teléfono.
enum Pendiente {
  /// Igual que en el servidor.
  ninguno,

  /// Se registró sin conexión: hay que hacer POST.
  crear,

  /// Se editó o se retiró sin conexión: hay que hacer PUT.
  actualizar,

  /// Se eliminó sin conexión: hay que hacer DELETE.
  eliminar,
}

/// Un alimento del teléfono con su estado de sincronización.
class RegistroAlimento {
  final Alimento alimento;
  final Pendiente pendiente;

  /// Integrante que lo registró, para enviarlo en el POST.
  final String? perfilId;

  /// Último rechazo del servidor (por ejemplo, un 400). Null si no hubo.
  final String? error;

  const RegistroAlimento(
    this.alimento, {
    this.pendiente = Pendiente.ninguno,
    this.perfilId,
    this.error,
  });

  String get id => alimento.id;
}

/// Un retiro del teléfono. [pendiente] indica que aún no llegó al servidor.
class RegistroMovimiento {
  final Movimiento movimiento;
  final bool pendiente;
  const RegistroMovimiento(this.movimiento, {this.pendiente = false});

  String get id => movimiento.id;
}

/// Lo que el repositorio necesita del almacenamiento local. Hay dos
/// implementaciones: SQLite en el teléfono y una en memoria para las pruebas.
abstract class AlmacenLocalInventario {
  /// Familia dueña de lo guardado. Al entrar con otra cuenta se vacía todo.
  Future<String?> familia();
  Future<void> fijarFamilia(String id);

  Future<List<RegistroAlimento>> alimentos();
  Future<RegistroAlimento?> alimento(String id);

  /// Guarda o reemplaza varios alimentos y borra otros, todo junto.
  Future<void> cambiarAlimentos({
    List<RegistroAlimento> guardar = const [],
    List<String> borrar = const [],
  });

  Future<List<RegistroMovimiento>> movimientos({String? alimentoId});

  /// Guarda o reemplaza varios retiros y borra otros, todo junto.
  Future<void> cambiarMovimientos({
    List<RegistroMovimiento> guardar = const [],
    List<String> borrar = const [],
  });

  /// Borra el inventario, los retiros y la familia.
  Future<void> vaciar();
}

/// Implementación en memoria. La usan las pruebas y sirve de valor por defecto.
class AlmacenLocalMemoria implements AlmacenLocalInventario {
  String? _familia;
  final _alimentos = <String, RegistroAlimento>{};
  final _movimientos = <String, RegistroMovimiento>{};

  @override
  Future<String?> familia() async => _familia;

  @override
  Future<void> fijarFamilia(String id) async => _familia = id;

  @override
  Future<List<RegistroAlimento>> alimentos() async => [..._alimentos.values];

  @override
  Future<RegistroAlimento?> alimento(String id) async => _alimentos[id];

  @override
  Future<void> cambiarAlimentos({
    List<RegistroAlimento> guardar = const [],
    List<String> borrar = const [],
  }) async {
    for (final id in borrar) {
      _alimentos.remove(id);
    }
    for (final r in guardar) {
      _alimentos[r.id] = r;
    }
  }

  @override
  Future<List<RegistroMovimiento>> movimientos({String? alimentoId}) async => [
    for (final m in _movimientos.values)
      if (alimentoId == null || m.movimiento.alimentoId == alimentoId) m,
  ];

  @override
  Future<void> cambiarMovimientos({
    List<RegistroMovimiento> guardar = const [],
    List<String> borrar = const [],
  }) async {
    for (final id in borrar) {
      _movimientos.remove(id);
    }
    for (final m in guardar) {
      _movimientos[m.id] = m;
    }
  }

  @override
  Future<void> vaciar() async {
    _familia = null;
    _alimentos.clear();
    _movimientos.clear();
  }
}

/// SQLite en el teléfono (paquete sqflite). Tres tablas: alimentos, movimientos
/// y meta (la familia dueña de los datos).
class AlmacenLocalSqlite implements AlmacenLocalInventario {
  static const version = 1;

  /// Para las pruebas en la PC: otra fábrica (sqflite_common_ffi) y una ruta
  /// en memoria. En el teléfono se usa la de sqflite y un archivo propio.
  final DatabaseFactory? fabrica;
  final String? ruta;

  AlmacenLocalSqlite({this.fabrica, this.ruta});

  Future<Database>? _base;
  Future<Database> get _db => _base ??= _abrir();

  Future<Database> _abrir() async {
    final f = fabrica ?? databaseFactory;
    final destino =
        ruta ?? '${await f.getDatabasesPath()}/nolobotes_inventario.db';
    return f.openDatabase(
      destino,
      options: OpenDatabaseOptions(version: version, onCreate: _crear),
    );
  }

  static Future<void> _crear(Database db, int version) async {
    await db.execute('''
      CREATE TABLE alimentos (
        id TEXT PRIMARY KEY,
        categoria_id INTEGER NOT NULL,
        nombre TEXT NOT NULL,
        cantidad REAL NOT NULL,
        unidad TEXT NOT NULL,
        ubicacion TEXT NOT NULL,
        fecha_ingreso TEXT NOT NULL,
        fecha_vencimiento TEXT NOT NULL,
        activo INTEGER NOT NULL,
        registrado_por TEXT,
        tiene_foto INTEGER NOT NULL DEFAULT 0,
        foto_actualizada_en TEXT,
        pendiente TEXT NOT NULL DEFAULT 'ninguno',
        perfil_id TEXT,
        ultimo_error TEXT
      )''');
    await db.execute('''
      CREATE TABLE movimientos (
        id TEXT PRIMARY KEY,
        alimento_id TEXT NOT NULL,
        nombre_alimento TEXT NOT NULL,
        cantidad REAL NOT NULL,
        unidad TEXT NOT NULL,
        destino TEXT NOT NULL,
        fecha TEXT NOT NULL,
        perfil_id TEXT,
        perfil TEXT,
        pendiente INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute(
      'CREATE INDEX idx_movimientos_alimento ON movimientos (alimento_id)',
    );
    await db.execute(
      'CREATE TABLE meta (clave TEXT PRIMARY KEY, valor TEXT)',
    );
  }

  @override
  Future<String?> familia() async {
    final filas = await (await _db).query(
      'meta',
      where: 'clave = ?',
      whereArgs: ['familia'],
    );
    return filas.isEmpty ? null : filas.first['valor'] as String?;
  }

  @override
  Future<void> fijarFamilia(String id) async => (await _db).insert('meta', {
    'clave': 'familia',
    'valor': id,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<List<RegistroAlimento>> alimentos() async => [
    for (final f in await (await _db).query('alimentos')) _leerAlimento(f),
  ];

  @override
  Future<RegistroAlimento?> alimento(String id) async {
    final filas = await (await _db).query(
      'alimentos',
      where: 'id = ?',
      whereArgs: [id],
    );
    return filas.isEmpty ? null : _leerAlimento(filas.first);
  }

  @override
  Future<void> cambiarAlimentos({
    List<RegistroAlimento> guardar = const [],
    List<String> borrar = const [],
  }) async {
    if (guardar.isEmpty && borrar.isEmpty) return;
    final lote = (await _db).batch();
    for (final id in borrar) {
      lote.delete('alimentos', where: 'id = ?', whereArgs: [id]);
    }
    for (final r in guardar) {
      lote.insert(
        'alimentos',
        _filaAlimento(r),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await lote.commit(noResult: true);
  }

  @override
  Future<List<RegistroMovimiento>> movimientos({String? alimentoId}) async => [
    for (final f in await (await _db).query(
      'movimientos',
      where: alimentoId == null ? null : 'alimento_id = ?',
      whereArgs: alimentoId == null ? null : [alimentoId],
      orderBy: 'fecha DESC',
    ))
      _leerMovimiento(f),
  ];

  @override
  Future<void> cambiarMovimientos({
    List<RegistroMovimiento> guardar = const [],
    List<String> borrar = const [],
  }) async {
    if (guardar.isEmpty && borrar.isEmpty) return;
    final lote = (await _db).batch();
    for (final id in borrar) {
      lote.delete('movimientos', where: 'id = ?', whereArgs: [id]);
    }
    for (final m in guardar) {
      lote.insert(
        'movimientos',
        _filaMovimiento(m),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await lote.commit(noResult: true);
  }

  @override
  Future<void> vaciar() async {
    final db = await _db;
    await db.transaction((t) async {
      await t.delete('alimentos');
      await t.delete('movimientos');
      await t.delete('meta');
    });
  }

  Future<void> cerrar() async {
    final base = _base;
    _base = null;
    if (base != null) await (await base).close();
  }

  static Map<String, Object?> _filaAlimento(RegistroAlimento r) {
    final a = r.alimento;
    return {
      'id': a.id,
      'categoria_id': a.categoriaId,
      'nombre': a.nombre,
      'cantidad': a.cantidad,
      'unidad': a.unidad,
      'ubicacion': a.ubicacion,
      'fecha_ingreso': fechaTexto(a.fechaIngreso),
      'fecha_vencimiento': fechaTexto(a.fechaVencimiento),
      'activo': a.activo ? 1 : 0,
      'registrado_por': a.registradoPor,
      'tiene_foto': a.tieneFoto ? 1 : 0,
      'foto_actualizada_en': a.fotoActualizadaEn?.toIso8601String(),
      'pendiente': r.pendiente.name,
      'perfil_id': r.perfilId,
      'ultimo_error': r.error,
    };
  }

  static RegistroAlimento _leerAlimento(Map<String, Object?> f) {
    final pendiente = Pendiente.values.asNameMap()[f['pendiente']];
    return RegistroAlimento(
      Alimento(
        id: f['id'] as String,
        categoriaId: f['categoria_id'] as int,
        nombre: f['nombre'] as String,
        cantidad: (f['cantidad'] as num).toDouble(),
        unidad: f['unidad'] as String,
        ubicacion: f['ubicacion'] as String,
        fechaIngreso: leerFecha(f['fecha_ingreso'] as String),
        fechaVencimiento: leerFecha(f['fecha_vencimiento'] as String),
        activo: f['activo'] == 1,
        registradoPor: f['registrado_por'] as String?,
        tieneFoto: f['tiene_foto'] == 1,
        fotoActualizadaEn: switch (f['foto_actualizada_en']) {
          final String texto => DateTime.tryParse(texto),
          _ => null,
        },
        porSubir: pendiente != null && pendiente != Pendiente.ninguno,
      ),
      pendiente: pendiente ?? Pendiente.ninguno,
      perfilId: f['perfil_id'] as String?,
      error: f['ultimo_error'] as String?,
    );
  }

  static Map<String, Object?> _filaMovimiento(RegistroMovimiento r) {
    final m = r.movimiento;
    return {
      'id': m.id,
      'alimento_id': m.alimentoId,
      'nombre_alimento': m.nombreAlimento,
      'cantidad': m.cantidad,
      'unidad': m.unidad,
      'destino': m.destino.codigo,
      'fecha': m.fecha.toUtc().toIso8601String(),
      'perfil_id': m.perfilId,
      'perfil': m.perfil,
      'pendiente': r.pendiente ? 1 : 0,
    };
  }

  static RegistroMovimiento _leerMovimiento(Map<String, Object?> f) =>
      RegistroMovimiento(
        Movimiento(
          id: f['id'] as String,
          alimentoId: f['alimento_id'] as String,
          nombreAlimento: f['nombre_alimento'] as String,
          cantidad: (f['cantidad'] as num).toDouble(),
          unidad: f['unidad'] as String,
          destino: Destino.desdeCodigo(f['destino'] as String),
          fecha: DateTime.parse(f['fecha'] as String),
          perfilId: f['perfil_id'] as String?,
          perfil: f['perfil'] as String?,
        ),
        pendiente: f['pendiente'] == 1,
      );
}
