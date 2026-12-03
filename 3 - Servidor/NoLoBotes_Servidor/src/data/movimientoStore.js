// Retiros de alimentos (consumido, usado en receta, regalado o desperdiciado). Solo se agregan: no se editan.
const { pool } = require("./pool");

const SELECCION = `
  SELECT m.id_movimiento AS id, m.id_alimento AS "alimentoId", m.nombre_alimento AS "nombreAlimento", m.cantidad,
         m.unidad, m.destino, m.fecha, m.id_perfil AS "perfilId", p.nombre AS perfil
  FROM movimientos m
  LEFT JOIN perfiles p ON p.id_perfil = m.id_perfil`;

async function listar(idFamilia, { alimentoId } = {}) {
  const { rows } = await pool.query(
    `${SELECCION} WHERE m.id_familia = $1 AND ($2::uuid IS NULL OR m.id_alimento = $2) ORDER BY m.fecha DESC`,
    [idFamilia, alimentoId ?? null]);
  return rows;
}

async function crear(idFamilia, datos) {
  const { rows } = await pool.query(
    `INSERT INTO movimientos (id_movimiento, id_familia, id_alimento, id_perfil, nombre_alimento, cantidad, unidad, destino, fecha)
     VALUES (COALESCE($1::uuid, gen_random_uuid()), $2, $3, $4, $5, $6, $7, $8, $9)
     RETURNING id_movimiento AS id`,
    [datos.id, idFamilia, datos.alimentoId, datos.perfilId, datos.nombreAlimento, datos.cantidad, datos.unidad,
      datos.destino, datos.fecha]);
  const creado = await pool.query(`${SELECCION} WHERE m.id_familia = $1 AND m.id_movimiento = $2`, [idFamilia, rows[0].id]);
  return creado.rows[0];
}

/** Indicador ODS 12.3 por mes, desde la vista v_impacto_mensual. */
async function impactoMensual(idFamilia) {
  const { rows } = await pool.query(
    `SELECT mes, retiros::int, aprovechados::int, desperdiciados::int, porcentaje_aprovechado AS "porcentajeAprovechado"
     FROM v_impacto_mensual WHERE id_familia = $1 ORDER BY mes DESC`, [idFamilia]);
  return rows;
}

module.exports = { listar, crear, impactoMensual };
