const config = require("../config");
const store = require("../data/alimentoStore");
const { validarAlimento, esUuid } = require("../validators/validaciones");

function leerId(req, res) {
  const { id } = req.params;
  if (!esUuid(id)) {
    res.status(400).json({ error: "El identificador debe ser un UUID válido" });
    return null;
  }
  return id.toLowerCase();
}

function rechazar(res, errores) {
  return res.status(400).json({ error: errores.join(". "), detalles: errores });
}

const noExiste = (res, id) => res.status(404).json({ error: `No existe un alimento con id ${id}` });

// GET /api/alimentos?estado=activos|todos&demora=ms
const obtenerAlimentos = async (req, res) => {
  const { estado = "activos" } = req.query;
  if (!["activos", "todos"].includes(estado)) {
    return res.status(400).json({ error: "El parámetro estado debe ser activos o todos" });
  }
  const demora = Math.min(Math.max(Number(req.query.demora) || 0, 0), config.demoraMaxima);
  if (demora > 0) await new Promise((listo) => setTimeout(listo, demora));
  return res.status(200).json(await store.listar(req.familia.id, { incluirRetirados: estado === "todos" }));
};

// GET /api/alimentos/:id
const obtenerAlimentoPorId = async (req, res) => {
  const id = leerId(req, res);
  if (id === null) return;
  const alimento = await store.buscar(req.familia.id, id);
  return alimento ? res.status(200).json(alimento) : noExiste(res, id);
};

// POST /api/alimentos  (el teléfono envía su propio UUID para poder registrar sin conexión)
const crearAlimento = async (req, res) => {
  const { errores, datos } = validarAlimento(req.body, { permitirId: true });
  if (errores.length) return rechazar(res, errores);
  try {
    const nuevo = await store.crear(req.familia.id, datos);
    return res.status(201).location(`/api/alimentos/${nuevo.id}`).json(nuevo);
  } catch (err) {
    if (err.code === "23505") return res.status(409).json({ error: `Ya existe un alimento con id ${datos.id}` });
    if (err.code === "23503" && err.constraint === "fk_alimentos_perfil") {
      return res.status(400).json({ error: "El perfil no pertenece a esta familia" });
    }
    if (err.code === "23503") return res.status(400).json({ error: `No existe la categoría ${datos.categoriaId}` });
    throw err;
  }
};

// PUT /api/alimentos/:id  (reemplaza el estado completo: datos, cantidad que queda y si sigue activo)
const actualizarAlimento = async (req, res) => {
  const id = leerId(req, res);
  if (id === null) return;
  if (req.body?.id && String(req.body.id).toLowerCase() !== id) {
    return res.status(400).json({ error: "El id del cuerpo no coincide con el de la ruta" });
  }
  const { errores, datos } = validarAlimento(req.body, { permitirId: false });
  if (errores.length) return rechazar(res, errores);
  try {
    const actualizado = await store.actualizar(req.familia.id, id, datos);
    return actualizado ? res.status(200).json(actualizado) : noExiste(res, id);
  } catch (err) {
    if (err.code === "23503") return res.status(400).json({ error: `No existe la categoría ${datos.categoriaId}` });
    throw err;
  }
};

// DELETE /api/alimentos/:id  (solo registros hechos por error: con retiros, la base lo impide)
const eliminarAlimento = async (req, res) => {
  const id = leerId(req, res);
  if (id === null) return;
  try {
    const nombre = await store.eliminar(req.familia.id, id);
    if (nombre === null) return noExiste(res, id);
    return res.status(200).json({ mensaje: `Alimento "${nombre}" eliminado`, id });
  } catch (err) {
    if (err.code === "23503") {
      return res.status(409).json({ error: "El alimento tiene retiros registrados: no se puede eliminar, solo retirar" });
    }
    throw err;
  }
};

// ------------------------------------------------------------------ fotos (RF-41)
// La foto es opcional: un alimento sin ella se ve con el icono de su categoría, como siempre.
// Los tipos aceptados son los que produce la cámara o la galería de un teléfono.
const TIPOS_DE_FOTO = ["image/jpeg", "image/png", "image/webp"];

// PUT /api/alimentos/:id/foto   (el cuerpo es la imagen, no JSON)
const guardarFoto = async (req, res) => {
  const id = leerId(req, res);
  if (id === null) return;
  const tipo = String(req.headers["content-type"] ?? "").split(";")[0].trim().toLowerCase();
  if (!TIPOS_DE_FOTO.includes(tipo)) {
    return res.status(415).json({
      error: `El tipo de la foto debe ser uno de: ${TIPOS_DE_FOTO.join(", ")}`
    });
  }
  if (!Buffer.isBuffer(req.body) || req.body.length === 0) {
    return res.status(400).json({ error: "La foto llegó vacía" });
  }
  const guardada = await store.guardarFoto(req.familia.id, id, tipo, req.body);
  if (!guardada) return noExiste(res, id);
  return res.status(200).json({ mensaje: "Foto guardada", id, bytes: req.body.length });
};

// GET /api/alimentos/:id/foto
const obtenerFoto = async (req, res) => {
  const id = leerId(req, res);
  if (id === null) return;
  const foto = await store.leerFoto(req.familia.id, id);
  if (foto === null) return res.status(404).json({ error: "Ese alimento no tiene foto" });
  // La imagen cambia solo cuando la familia la reemplaza, así que vale guardarla en caché;
  // "private" porque pertenece a una familia y no debe quedar en caches compartidas.
  res.set("Content-Type", foto.tipo);
  res.set("Cache-Control", "private, max-age=86400");
  res.set("Last-Modified", new Date(foto.actualizadaEn).toUTCString());
  return res.status(200).send(foto.bytes);
};

// DELETE /api/alimentos/:id/foto
const eliminarFoto = async (req, res) => {
  const id = leerId(req, res);
  if (id === null) return;
  const borrada = await store.borrarFoto(req.familia.id, id);
  if (!borrada) return res.status(404).json({ error: "Ese alimento no tiene foto" });
  return res.status(200).json({ mensaje: "Foto eliminada", id });
};

module.exports = {
  obtenerAlimentos, obtenerAlimentoPorId, crearAlimento, actualizarAlimento, eliminarAlimento,
  guardarFoto, obtenerFoto, eliminarFoto, TIPOS_DE_FOTO
};
