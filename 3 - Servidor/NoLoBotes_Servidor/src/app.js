const express = require("express");
const { version } = require("../package.json");
const estadoRoutes = require("./routes/estadoRoutes");
const cuentaRoutes = require("./routes/cuentaRoutes");
const perfilRoutes = require("./routes/perfilRoutes");
const alimentoRoutes = require("./routes/alimentoRoutes");
const movimientoRoutes = require("./routes/movimientoRoutes");
const { requiereSesion } = require("./middleware/autenticacion");
const { rutaNoEncontrada, manejarErrores } = require("./middleware/errores");

/** Crea la aplicación Express. Las pruebas la levantan en un puerto libre sin el registro de consola. */
function crearApp({ registrar = true } = {}) {
  const app = express();
  app.disable("x-powered-by");
  app.use(express.json({ limit: "100kb" }));

  // Cada solicitud en la consola: durante la demostración se ve qué envía la app y qué responde el servidor.
  if (registrar) {
    app.use((req, res, next) => {
      const inicio = Date.now();
      res.on("finish", () => console.log(`${req.method} ${req.originalUrl} → ${res.statusCode} (${Date.now() - inicio} ms)`));
      next();
    });
  }

  app.get("/", (_req, res) => {
    res.json({ nombre: "NoLoBotes API", version, estado: "OK", api: "/api", salud: "/api/estado" });
  });

  app.use("/api", estadoRoutes);
  app.use("/api", cuentaRoutes);
  // Todo lo que sigue necesita una sesión y trabaja solo con los datos de esa familia.
  app.use("/api", requiereSesion);
  app.use("/api", perfilRoutes);
  app.use("/api", alimentoRoutes);
  app.use("/api", movimientoRoutes);

  app.use(rutaNoEncontrada);
  app.use(manejarErrores);
  return app;
}

module.exports = { crearApp };
