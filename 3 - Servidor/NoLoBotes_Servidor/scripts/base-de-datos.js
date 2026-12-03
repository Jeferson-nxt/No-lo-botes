// Crea la base de datos de NoLoBotes en PostgreSQL y ejecuta los scripts de db/ en orden.
//   npm run db:crear       → crea la base si no existe; aplica el esquema, las categorías y los ejemplos.
//   npm run db:reiniciar   → la borra y la vuelve a crear (antes de una demostración).
// Con --sin-ejemplos se omite db/03_ejemplos.sql. Los scripts se pueden repetir sin duplicar datos.
const fs = require("fs");
const path = require("path");
const { Client } = require("pg");
const config = require("../src/config");

const CARPETA_SQL = path.join(__dirname, "..", "db");

async function prepararBase({ nombre = config.baseDeDatos.database, reiniciar = false, ejemplos = true } = {}) {
  // El nombre va dentro del SQL (CREATE DATABASE no acepta parámetros): solo letras, números y guion bajo.
  if (!/^[a-z_][a-z0-9_]*$/.test(nombre)) throw new Error(`Nombre de base no permitido: ${nombre}`);

  const admin = new Client({ ...config.baseDeDatos, database: "postgres" });
  await admin.connect();
  try {
    if (reiniciar) await admin.query(`DROP DATABASE IF EXISTS ${nombre} WITH (FORCE)`);
    const existe = await admin.query("SELECT 1 FROM pg_database WHERE datname = $1", [nombre]);
    if (existe.rowCount === 0) await admin.query(`CREATE DATABASE ${nombre}`);
  } finally {
    await admin.end();
  }

  const base = new Client({ ...config.baseDeDatos, database: nombre });
  await base.connect();
  try {
    const archivos = ["01_esquema.sql", "02_categorias.sql", ...(ejemplos ? ["03_ejemplos.sql"] : [])];
    for (const archivo of archivos) {
      await base.query(fs.readFileSync(path.join(CARPETA_SQL, archivo), "utf8"));
    }
    const { rows } = await base.query(
      "SELECT (SELECT count(*) FROM alimentos)::int AS alimentos, (SELECT count(*) FROM movimientos)::int AS movimientos");
    return rows[0];
  } finally {
    await base.end();
  }
}

if (require.main === module) {
  const accion = process.argv[2];
  if (!["crear", "reiniciar"].includes(accion)) {
    console.error("Uso: node scripts/base-de-datos.js crear|reiniciar [--sin-ejemplos]");
    process.exit(1);
  }
  const nombre = config.baseDeDatos.database;
  prepararBase({ nombre, reiniciar: accion === "reiniciar", ejemplos: !process.argv.includes("--sin-ejemplos") })
    .then(({ alimentos, movimientos }) => {
      console.log(`Base "${nombre}" lista: ${alimentos} alimentos y ${movimientos} retiros.`);
    })
    .catch((err) => {
      console.error(`No se pudo preparar la base "${nombre}": ${err.message}`);
      console.error("Revisa que PostgreSQL esté iniciado y los datos de conexión (PGHOST, PGUSER, PGPASSWORD en .env).");
      process.exit(1);
    });
}

module.exports = { prepararBase };
