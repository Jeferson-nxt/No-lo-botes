const express = require("express");
const { obtenerMovimientos, registrarMovimiento, obtenerImpacto } = require("../controllers/movimientoController");

const router = express.Router();
router.get("/movimientos", obtenerMovimientos);
router.post("/movimientos", registrarMovimiento);
router.get("/impacto", obtenerImpacto);

module.exports = router;
