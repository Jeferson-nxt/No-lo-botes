// Familias, perfiles y sesiones. Una familia entra con un correo y una contraseña; cada integrante es un perfil.
const { pool } = require("./pool");
const config = require("../config");

const FAMILIA = "id_familia AS id, nombre, correo";
const PERFIL = "id_perfil AS id, nombre";

/** La familia y su primer perfil se crean juntos: no puede quedar una cuenta sin integrantes. */
async function registrarFamilia({ nombreFamilia, correo, claveHash, nombrePerfil }) {
  const cliente = await pool.connect();
  try {
    await cliente.query("BEGIN");
    const familia = await cliente.query(
      `INSERT INTO familias (nombre, correo, clave_hash) VALUES ($1, $2, $3) RETURNING ${FAMILIA}`,
      [nombreFamilia, correo, claveHash]);
    const perfil = await cliente.query(
      `INSERT INTO perfiles (id_familia, nombre) VALUES ($1, $2) RETURNING ${PERFIL}`,
      [familia.rows[0].id, nombrePerfil]);
    await cliente.query("COMMIT");
    return { familia: familia.rows[0], perfiles: perfil.rows };
  } catch (err) {
    await cliente.query("ROLLBACK");
    throw err;
  } finally {
    cliente.release();
  }
}

async function buscarPorCorreo(correo) {
  const { rows } = await pool.query(
    `SELECT ${FAMILIA}, clave_hash AS "claveHash", uid_firebase AS "uidFirebase" FROM familias WHERE correo = $1`,
    [correo]);
  return rows[0] ?? null;
}

/** La familia ya vinculó esta cuenta de Firebase. La llave es el uid, no el correo: en Firebase el correo se puede cambiar. */
async function buscarPorUidFirebase(uid) {
  const { rows } = await pool.query(`SELECT ${FAMILIA} FROM familias WHERE uid_firebase = $1`, [uid]);
  return rows[0] ?? null;
}

/**
 * Une una cuenta de Firebase a una familia que ya existe, por su correo verificado.
 * Solo escribe si la familia no tenía otro uid: dos cuentas de Firebase no pueden
 * quedarse con la misma familia. Devuelve null si ya estaba tomada por otro uid.
 */
async function vincularFirebase(idFamilia, uid) {
  const { rows } = await pool.query(
    `UPDATE familias SET uid_firebase = $2
      WHERE id_familia = $1 AND (uid_firebase IS NULL OR uid_firebase = $2)
      RETURNING ${FAMILIA}`,
    [idFamilia, uid]);
  return rows[0] ?? null;
}

/** Primera entrada con Firebase: crea la familia y su primer perfil, sin contraseña propia. */
async function registrarFamiliaConFirebase({ nombreFamilia, correo, uid, nombrePerfil }) {
  const cliente = await pool.connect();
  try {
    await cliente.query("BEGIN");
    const familia = await cliente.query(
      `INSERT INTO familias (nombre, correo, uid_firebase) VALUES ($1, $2, $3) RETURNING ${FAMILIA}`,
      [nombreFamilia, correo, uid]);
    const perfil = await cliente.query(
      `INSERT INTO perfiles (id_familia, nombre) VALUES ($1, $2) RETURNING ${PERFIL}`,
      [familia.rows[0].id, nombrePerfil]);
    await cliente.query("COMMIT");
    return { familia: familia.rows[0], perfiles: perfil.rows };
  } catch (err) {
    await cliente.query("ROLLBACK");
    throw err;
  } finally {
    cliente.release();
  }
}

async function listarPerfiles(idFamilia) {
  const { rows } = await pool.query(`SELECT ${PERFIL} FROM perfiles WHERE id_familia = $1 ORDER BY creado_en, nombre`, [idFamilia]);
  return rows;
}

async function crearPerfil(idFamilia, nombre) {
  const { rows } = await pool.query(
    `INSERT INTO perfiles (id_familia, nombre) VALUES ($1, $2) RETURNING ${PERFIL}`, [idFamilia, nombre]);
  return rows[0];
}

async function abrirSesion(idFamilia, tokenHash) {
  await pool.query("DELETE FROM sesiones WHERE id_familia = $1 AND expira_en <= now()", [idFamilia]);
  await pool.query(
    "INSERT INTO sesiones (token_hash, id_familia, expira_en) VALUES ($1, $2, now() + make_interval(days => $3))",
    [tokenHash, idFamilia, config.diasDeSesion]);
}

/** Cada uso renueva el plazo: una familia que usa la app a diario no vuelve a escribir su contraseña. */
async function familiaDeSesion(tokenHash) {
  const { rows } = await pool.query(
    `UPDATE sesiones s SET expira_en = now() + make_interval(days => $2)
     FROM familias f
     WHERE s.token_hash = $1 AND s.expira_en > now() AND f.id_familia = s.id_familia
     RETURNING f.id_familia AS id, f.nombre, f.correo`,
    [tokenHash, config.diasDeSesion]);
  return rows[0] ?? null;
}

async function cerrarSesion(tokenHash) {
  await pool.query("DELETE FROM sesiones WHERE token_hash = $1", [tokenHash]);
}

module.exports = {
  registrarFamilia, registrarFamiliaConFirebase, buscarPorCorreo, buscarPorUidFirebase, vincularFirebase,
  listarPerfiles, crearPerfil, abrirSesion, familiaDeSesion, cerrarSesion
};
