const store = require("../data/cuentaStore");
const { hashDeToken } = require("../seguridad/claves");

/** Exige "Authorization: Bearer <token>". Deja en req.familia la familia dueña de los datos de la solicitud. */
async function requiereSesion(req, res, next) {
  const coincidencia = /^Bearer ([A-Za-z0-9_-]{20,})$/.exec(req.get("authorization") ?? "");
  const tokenHash = coincidencia ? hashDeToken(coincidencia[1]) : null;
  const familia = tokenHash ? await store.familiaDeSesion(tokenHash) : null;
  if (!familia) return res.status(401).json({ error: "Tu sesión terminó. Inicia sesión otra vez" });
  req.familia = familia;
  req.tokenHash = tokenHash;
  return next();
}

module.exports = { requiereSesion };
