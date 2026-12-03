const config = require("./config");
const { crearApp } = require("./app");
const { pool } = require("./data/pool");

const servidor = crearApp().listen(config.puerto, config.host, () => {
  const { host, port, database } = config.baseDeDatos;
  console.log(`NoLoBotes API en http://localhost:${config.puerto}/api`);
  console.log(`Emulador Android: http://10.0.2.2:${config.puerto}/api/`);
  console.log(`Teléfono por USB: adb reverse tcp:${config.puerto} tcp:${config.puerto} y http://localhost:${config.puerto}/api/`);
  console.log(`Base de datos: PostgreSQL ${host}:${port}/${database}`);
});

// Ctrl + C: deja de aceptar solicitudes y cierra las conexiones a PostgreSQL.
process.on("SIGINT", () => {
  servidor.close(() => pool.end().then(() => process.exit(0)));
});
