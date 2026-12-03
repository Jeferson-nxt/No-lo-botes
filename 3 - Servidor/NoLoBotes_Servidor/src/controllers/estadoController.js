const { version } = require("../../package.json");
const alimentoStore = require("../data/alimentoStore");
const categoriaStore = require("../data/categoriaStore");
const { baseNoDisponible } = require("../middleware/errores");

const SERVICIO = "NoLoBotes API";

// GET /api/estado  (la app lo usa en Ajustes → "Probar conexión")
const obtenerEstado = async (_req, res) => {
  try {
    const alimentosActivos = await alimentoStore.contarActivos();
    return res.status(200).json({ servicio: SERVICIO, version, estado: "OK", baseDeDatos: "OK", alimentosActivos,
      hora: new Date().toISOString() });
  } catch (err) {
    if (!baseNoDisponible(err)) throw err;
    return res.status(503).json({ servicio: SERVICIO, version, estado: "SIN_BASE_DE_DATOS", baseDeDatos: "NO DISPONIBLE",
      error: "La base de datos no está disponible. Intenta en un momento" });
  }
};

// GET /api/categorias
const obtenerCategorias = async (_req, res) => res.status(200).json(await categoriaStore.listar());

module.exports = { obtenerEstado, obtenerCategorias, SERVICIO };
