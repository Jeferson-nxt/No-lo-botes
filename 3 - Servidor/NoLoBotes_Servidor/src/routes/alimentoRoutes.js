const express = require("express");
const {
  obtenerAlimentos,
  obtenerAlimentoPorId,
  crearAlimento,
  actualizarAlimento,
  eliminarAlimento,
  guardarFoto,
  obtenerFoto,
  eliminarFoto,
  TIPOS_DE_FOTO
} = require("../controllers/alimentoController");

const router = express.Router();

// La foto llega como bytes, no como JSON: este lector solo actúa en esa ruta y solo para
// imágenes. 2 MB sobra para una foto ya reducida por la app; por encima de eso Express
// responde 413 sin llegar a tocar la base.
const leerImagen = express.raw({ type: TIPOS_DE_FOTO, limit: "2mb" });

router.get("/alimentos", obtenerAlimentos);
router.get("/alimentos/:id", obtenerAlimentoPorId);
router.post("/alimentos", crearAlimento);
router.put("/alimentos/:id", actualizarAlimento);
router.delete("/alimentos/:id", eliminarAlimento);

// Las rutas de foto van después para que "/alimentos/:id" no se quede con "/alimentos/:id/foto".
router.get("/alimentos/:id/foto", obtenerFoto);
router.put("/alimentos/:id/foto", leerImagen, guardarFoto);
router.delete("/alimentos/:id/foto", eliminarFoto);

module.exports = router;
