const express = require("express");
const { obtenerEstado, obtenerCategorias } = require("../controllers/estadoController");

const router = express.Router();
router.get("/estado", obtenerEstado);
router.get("/categorias", obtenerCategorias);

module.exports = router;
