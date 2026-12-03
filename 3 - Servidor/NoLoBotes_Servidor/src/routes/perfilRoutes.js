const express = require("express");
const { obtenerSesion, salir, obtenerPerfiles, crearPerfil } = require("../controllers/cuentaController");

const router = express.Router();
router.get("/auth/sesion", obtenerSesion);
router.post("/auth/salir", salir);
router.get("/perfiles", obtenerPerfiles);
router.post("/perfiles", crearPerfil);

module.exports = router;
