const { pool } = require("./pool");

async function listar() {
  const { rows } = await pool.query("SELECT id_categoria AS id, nombre FROM categorias ORDER BY id_categoria");
  return rows;
}

module.exports = { listar };
