// Conexión a PostgreSQL: un pool de conexiones compartido por todo el servidor.
const { Pool, types } = require("pg");
const config = require("../config");

// DATE llega como texto "AAAA-MM-DD". Convertirlo a Date de JavaScript lo correría un día por la zona horaria.
types.setTypeParser(types.builtins.DATE, (valor) => valor);
// NUMERIC llega como texto para no perder precisión; las cantidades caben sin problema en un número.
types.setTypeParser(types.builtins.NUMERIC, (valor) => Number(valor));

const pool = new Pool({ ...config.baseDeDatos, max: 10, connectionTimeoutMillis: 5000 });

// Una conexión inactiva que se cae (por ejemplo, si se reinicia PostgreSQL) no debe tumbar el servidor.
pool.on("error", (err) => console.error("PostgreSQL:", err.message));

module.exports = { pool };
