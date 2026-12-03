// Respuestas de error en JSON: { "error": "mensaje para el usuario" }. Nunca se envían trazas al cliente;
// el detalle técnico queda en la consola del servidor.

// Códigos de error de "pg" y de PostgreSQL que significan que la base no está disponible.
const SIN_BASE = new Set(["ECONNREFUSED", "ENOTFOUND", "ETIMEDOUT", "EAI_AGAIN", "57P01", "57P02", "57P03",
  "3D000", "28P01", "28000", "53300"]);

function baseNoDisponible(err) {
  return SIN_BASE.has(err?.code) || /connection terminated|timeout exceeded when trying to connect/i.test(err?.message ?? "");
}

function rutaNoEncontrada(req, res) {
  res.status(404).json({ error: `Ruta no encontrada: ${req.method} ${req.originalUrl}` });
}

// Express 5 envía aquí también los errores de las funciones async de los controladores.
function manejarErrores(err, _req, res, _next) {
  if (err.type === "entity.parse.failed") {
    return res.status(400).json({ error: "El cuerpo de la solicitud no es un JSON válido" });
  }
  if (err.type === "entity.too.large") {
    return res.status(413).json({ error: "El cuerpo de la solicitud es demasiado grande" });
  }
  if (baseNoDisponible(err)) {
    console.error(`Base de datos no disponible (${err.code ?? err.message}). ¿PostgreSQL está iniciado y se ejecutó "npm run db:crear"?`);
    return res.status(503).json({ error: "La base de datos no está disponible. Intenta en un momento" });
  }
  // Restricciones CHECK o tipos inválidos que pasaron la validación: la base es la última defensa.
  if (["23514", "22P02", "22007", "22008"].includes(err.code)) {
    return res.status(400).json({ error: "Los datos no cumplen las reglas de la base de datos" });
  }
  console.error(err);
  return res.status(500).json({ error: "Error interno del servidor" });
}

module.exports = { rutaNoEncontrada, manejarErrores, baseNoDisponible };
