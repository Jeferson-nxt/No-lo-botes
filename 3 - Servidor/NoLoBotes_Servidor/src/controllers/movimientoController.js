const store = require("../data/movimientoStore");
const { validarMovimiento, esUuid } = require("../validators/validaciones");

// GET /api/movimientos?alimentoId=uuid
const obtenerMovimientos = async (req, res) => {
  const { alimentoId } = req.query;
  if (alimentoId !== undefined && !esUuid(alimentoId)) {
    return res.status(400).json({ error: "alimentoId debe ser un UUID válido" });
  }
  return res.status(200).json(await store.listar(req.familia.id, { alimentoId }));
};

// POST /api/movimientos  (un retiro registrado en el teléfono; el id lo pone el teléfono)
const registrarMovimiento = async (req, res) => {
  const { errores, datos } = validarMovimiento(req.body);
  if (errores.length) return res.status(400).json({ error: errores.join(". "), detalles: errores });
  try {
    return res.status(201).json(await store.crear(req.familia.id, datos));
  } catch (err) {
    if (err.code === "23505") return res.status(409).json({ error: `Ya existe un retiro con id ${datos.id}` });
    if (err.code === "23503" && err.constraint === "fk_movimientos_perfil") {
      return res.status(400).json({ error: "El perfil no pertenece a esta familia" });
    }
    if (err.code === "23503") return res.status(404).json({ error: `No existe un alimento con id ${datos.alimentoId}` });
    throw err;
  }
};

// GET /api/impacto  (vista v_impacto_mensual: % aprovechado por mes, meta ODS 12.3)
const obtenerImpacto = async (req, res) => res.status(200).json(await store.impactoMensual(req.familia.id));

module.exports = { obtenerMovimientos, registrarMovimiento, obtenerImpacto };
