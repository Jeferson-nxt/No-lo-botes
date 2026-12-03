const express = require("express");
const { registrar, ingresar, ingresarConFirebase } = require("../controllers/cuentaController");

// Rutas públicas: todavía no hay sesión.
const router = express.Router();
router.post("/auth/registro", registrar);
router.post("/auth/ingreso", ingresar);
// Entrar con Firebase Authentication: el ID token hace de credencial y el servidor
// devuelve el mismo token de sesión que /auth/ingreso.
router.post("/auth/firebase", ingresarConFirebase);

module.exports = router;
