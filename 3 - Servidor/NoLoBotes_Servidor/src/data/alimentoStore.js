// Acceso a la tabla alimentos con SQL parametrizado ($1, $2…): nunca se concatena texto del cliente.
// Todas las consultas filtran por familia: una familia no puede leer ni cambiar los datos de otra.
const { pool } = require("./pool");

// Columnas en camelCase: el JSON de la API coincide con los modelos Kotlin de la app.
const SELECCION = `
  SELECT a.id_alimento AS id, a.id_categoria AS "categoriaId", c.nombre AS categoria, a.nombre, a.cantidad,
         a.unidad, a.ubicacion, a.fecha_ingreso AS "fechaIngreso", a.fecha_vencimiento AS "fechaVencimiento",
         a.activo, a.creado_en AS "creadoEn", a.actualizado_en AS "actualizadoEn",
         a.id_perfil_registro AS "registradoPorId", p.nombre AS "registradoPor",
         (f.id_alimento IS NOT NULL) AS "tieneFoto", f.actualizada_en AS "fotoActualizadaEn"
  FROM alimentos a
  JOIN categorias c ON c.id_categoria = a.id_categoria
  LEFT JOIN perfiles p ON p.id_perfil = a.id_perfil_registro
  LEFT JOIN fotos_alimento f ON f.id_familia = a.id_familia AND f.id_alimento = a.id_alimento`;

/** Primero lo que vence antes (RN-05). Sin incluirRetirados, solo el inventario activo. */
async function listar(idFamilia, { incluirRetirados = false } = {}) {
  const { rows } = await pool.query(
    `${SELECCION} WHERE a.id_familia = $1 AND ($2 OR a.activo) ORDER BY a.fecha_vencimiento, a.nombre`,
    [idFamilia, incluirRetirados]);
  return rows;
}

async function buscar(idFamilia, id) {
  const { rows } = await pool.query(`${SELECCION} WHERE a.id_familia = $1 AND a.id_alimento = $2`, [idFamilia, id]);
  return rows[0] ?? null;
}

/** Inserta y devuelve el alimento completo. Si el cliente no envía id, lo genera PostgreSQL. */
async function crear(idFamilia, datos) {
  const { rows } = await pool.query(
    `INSERT INTO alimentos (id_alimento, id_familia, id_categoria, id_perfil_registro, nombre, cantidad, unidad,
                            ubicacion, fecha_ingreso, fecha_vencimiento, activo)
     VALUES (COALESCE($1::uuid, gen_random_uuid()), $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
     RETURNING id_alimento AS id`,
    [datos.id, idFamilia, datos.categoriaId, datos.perfilId, datos.nombre, datos.cantidad, datos.unidad,
      datos.ubicacion, datos.fechaIngreso, datos.fechaVencimiento, datos.activo]);
  return buscar(idFamilia, rows[0].id);
}

/** Reemplaza el estado completo (PUT), sin tocar quién lo registró. Devuelve null si el id no existe. */
async function actualizar(idFamilia, id, datos) {
  const { rowCount } = await pool.query(
    `UPDATE alimentos
     SET id_categoria = $3, nombre = $4, cantidad = $5, unidad = $6, ubicacion = $7,
         fecha_ingreso = $8, fecha_vencimiento = $9, activo = $10
     WHERE id_familia = $1 AND id_alimento = $2`,
    [idFamilia, id, datos.categoriaId, datos.nombre, datos.cantidad, datos.unidad, datos.ubicacion,
      datos.fechaIngreso, datos.fechaVencimiento, datos.activo]);
  return rowCount === 0 ? null : buscar(idFamilia, id);
}

/** Devuelve el nombre del alimento borrado o null si no existía. */
async function eliminar(idFamilia, id) {
  const { rows } = await pool.query(
    "DELETE FROM alimentos WHERE id_familia = $1 AND id_alimento = $2 RETURNING nombre", [idFamilia, id]);
  return rows[0]?.nombre ?? null;
}

/** Total del servidor para GET /api/estado, que es público y no muestra datos de ninguna familia. */
async function contarActivos() {
  const { rows } = await pool.query("SELECT count(*)::int AS total FROM alimentos WHERE activo");
  return rows[0].total;
}

// ---------------------------------------------------------------- fotos (RF-41)
// Los bytes se guardan en la base, no en el disco: así la foto viaja con el respaldo de
// PostgreSQL, no hay carpetas que sincronizar y borrar el alimento se lleva la imagen.

/** Guarda o reemplaza la foto. Devuelve false si el alimento no es de esta familia. */
async function guardarFoto(idFamilia, id, tipo, bytes) {
  const { rowCount } = await pool.query(
    `INSERT INTO fotos_alimento (id_familia, id_alimento, tipo, bytes)
     SELECT $1, $2, $3, $4
     WHERE EXISTS (SELECT 1 FROM alimentos WHERE id_familia = $1 AND id_alimento = $2)
     ON CONFLICT (id_familia, id_alimento)
     DO UPDATE SET tipo = EXCLUDED.tipo, bytes = EXCLUDED.bytes, actualizada_en = now()`,
    [idFamilia, id, tipo, bytes]);
  return rowCount > 0;
}

/** Devuelve { tipo, bytes, actualizadaEn } o null si ese alimento no tiene foto. */
async function leerFoto(idFamilia, id) {
  const { rows } = await pool.query(
    `SELECT tipo, bytes, actualizada_en AS "actualizadaEn"
     FROM fotos_alimento WHERE id_familia = $1 AND id_alimento = $2`, [idFamilia, id]);
  return rows[0] ?? null;
}

/** Devuelve true si había foto y se borró. */
async function borrarFoto(idFamilia, id) {
  const { rowCount } = await pool.query(
    "DELETE FROM fotos_alimento WHERE id_familia = $1 AND id_alimento = $2", [idFamilia, id]);
  return rowCount > 0;
}

module.exports = {
  listar, buscar, crear, actualizar, eliminar, contarActivos,
  guardarFoto, leerFoto, borrarFoto
};
