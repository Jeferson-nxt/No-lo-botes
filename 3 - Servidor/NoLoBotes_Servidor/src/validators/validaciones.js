// Validación de los cuerpos JSON. Mismas reglas que FoodValidator y ConsumptionRule en la app,
// para que el servidor no dependa de que el cliente haya validado. Devuelve { errores, datos } normalizados.

const UNIDADES = ["unidad", "kg", "g", "L", "ml"];
const UBICACIONES = ["Despensa", "Refrigerador", "Congelador"];
const DESTINOS = ["CONSUMIDO", "USADO", "REGALADO", "DESPERDICIADO"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const esUuid = (valor) => typeof valor === "string" && UUID.test(valor);

/** "AAAA-MM-DD" que exista en el calendario (rechaza 2026-02-30). */
function esFecha(valor) {
  if (typeof valor !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(valor)) return false;
  const fecha = new Date(`${valor}T00:00:00Z`);
  return !Number.isNaN(fecha.getTime()) && fecha.toISOString().slice(0, 10) === valor;
}

function texto(valor) {
  return typeof valor === "string" ? valor.trim() : "";
}

function cantidadValida(valor) {
  return typeof valor === "number" && Number.isFinite(valor) && valor > 0;
}

/** El autor es opcional porque hay registros anteriores a las cuentas; si viene, debe ser un UUID. */
function revisarPerfil(valor, errores) {
  if (valor !== undefined && valor !== null && !esUuid(valor)) errores.push("perfilId debe ser el UUID de un perfil");
}

const CORREO = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function correoNormalizado(valor) {
  return texto(valor).toLowerCase();
}

function revisarNombrePerfil(nombre, errores) {
  if (!nombre) errores.push("El nombre del perfil es obligatorio");
  else if (nombre.length > 30) errores.push("El nombre del perfil debe tener hasta 30 caracteres");
}

/** Crear una cuenta: familia, correo, contraseña y el primer integrante. */
function validarRegistro(body) {
  const errores = [];
  const b = body && typeof body === "object" ? body : {};
  const nombreFamilia = texto(b.nombreFamilia);
  const correo = correoNormalizado(b.correo);
  const nombrePerfil = texto(b.nombrePerfil);

  if (!nombreFamilia) errores.push("El nombre de la familia es obligatorio");
  else if (nombreFamilia.length > 60) errores.push("El nombre de la familia debe tener hasta 60 caracteres");
  if (!CORREO.test(correo) || correo.length > 120) errores.push("Escribe un correo válido");
  if (typeof b.clave !== "string" || b.clave.length < 8 || b.clave.length > 128)
    errores.push("La contraseña debe tener entre 8 y 128 caracteres");
  revisarNombrePerfil(nombrePerfil, errores);

  return { errores, datos: { nombreFamilia, correo, clave: b.clave, nombrePerfil } };
}

function validarIngreso(body) {
  const errores = [];
  const b = body && typeof body === "object" ? body : {};
  const correo = correoNormalizado(b.correo);

  if (!correo) errores.push("El correo es obligatorio");
  if (typeof b.clave !== "string" || !b.clave || b.clave.length > 128) errores.push("La contraseña es obligatoria");

  return { errores, datos: { correo, clave: b.clave } };
}

/**
 * Entrar con Firebase Authentication. La identidad y el correo los afirma el ID token
 * firmado por Google, no este cuerpo: aquí solo se validan los nombres que la app puede
 * proponer la primera vez. Son opcionales; si faltan, se deducen del token.
 */
function validarIngresoFirebase(body) {
  const errores = [];
  const b = body && typeof body === "object" ? body : {};
  const nombreFamilia = texto(b.nombreFamilia);
  const nombrePerfil = texto(b.nombrePerfil);

  if (typeof b.idToken !== "string" || !b.idToken.trim()) errores.push("Falta el token de Firebase");
  if (nombreFamilia.length > 60) errores.push("El nombre de la familia debe tener hasta 60 caracteres");
  if (nombrePerfil.length > 30) errores.push("El nombre del perfil debe tener hasta 30 caracteres");

  return { errores, datos: { idToken: texto(b.idToken), nombreFamilia, nombrePerfil } };
}

function validarPerfil(body) {
  const errores = [];
  const nombre = texto(body && typeof body === "object" ? body.nombre : "");
  revisarNombrePerfil(nombre, errores);
  return { errores, datos: { nombre } };
}

/** Alimento para POST (con id opcional) o PUT (el id va en la ruta). */
function validarAlimento(body, { permitirId }) {
  const errores = [];
  const b = body && typeof body === "object" ? body : {};
  const nombre = texto(b.nombre);

  if (permitirId && b.id !== undefined && b.id !== null && !esUuid(b.id))
    errores.push("El id debe ser un UUID válido");
  if (!nombre) errores.push("El nombre es obligatorio");
  else if (nombre.length > 80) errores.push("El nombre debe tener hasta 80 caracteres");
  if (!cantidadValida(b.cantidad)) errores.push("La cantidad debe ser un número mayor que cero");
  if (!Number.isInteger(b.categoriaId) || b.categoriaId <= 0) errores.push("La categoría es obligatoria");
  if (!UNIDADES.includes(b.unidad)) errores.push(`La unidad debe ser una de: ${UNIDADES.join(", ")}`);
  if (!UBICACIONES.includes(b.ubicacion)) errores.push(`La ubicación debe ser una de: ${UBICACIONES.join(", ")}`);
  if (!esFecha(b.fechaIngreso)) errores.push("La fecha de ingreso debe tener el formato AAAA-MM-DD");
  if (!esFecha(b.fechaVencimiento)) errores.push("La fecha de vencimiento debe tener el formato AAAA-MM-DD");
  else if (esFecha(b.fechaIngreso) && b.fechaVencimiento < b.fechaIngreso)
    errores.push("El vencimiento no puede ser anterior al ingreso");
  if (b.activo !== undefined && typeof b.activo !== "boolean") errores.push("activo debe ser true o false");
  revisarPerfil(b.perfilId, errores);

  return {
    errores,
    datos: {
      perfilId: b.perfilId ?? null,
      id: permitirId ? b.id ?? null : null,
      categoriaId: b.categoriaId,
      nombre,
      cantidad: cantidadValida(b.cantidad) ? Math.round(b.cantidad * 1000) / 1000 : b.cantidad,
      unidad: b.unidad,
      ubicacion: b.ubicacion,
      fechaIngreso: b.fechaIngreso,
      fechaVencimiento: b.fechaVencimiento,
      activo: b.activo ?? true
    }
  };
}

/** Retiro de un alimento (POST /api/movimientos). */
function validarMovimiento(body) {
  const errores = [];
  const b = body && typeof body === "object" ? body : {};
  const nombreAlimento = texto(b.nombreAlimento);
  const fecha = typeof b.fecha === "string" ? new Date(b.fecha) : null;

  if (b.id !== undefined && b.id !== null && !esUuid(b.id)) errores.push("El id debe ser un UUID válido");
  if (!esUuid(b.alimentoId)) errores.push("alimentoId debe ser el UUID de un alimento");
  if (!nombreAlimento) errores.push("El nombre del alimento es obligatorio");
  if (!cantidadValida(b.cantidad)) errores.push("La cantidad debe ser un número mayor que cero");
  if (!UNIDADES.includes(b.unidad)) errores.push(`La unidad debe ser una de: ${UNIDADES.join(", ")}`);
  if (!DESTINOS.includes(b.destino)) errores.push(`El destino debe ser uno de: ${DESTINOS.join(", ")}`);
  if (!fecha || Number.isNaN(fecha.getTime())) errores.push("La fecha debe ser una fecha y hora ISO 8601");
  revisarPerfil(b.perfilId, errores);

  return {
    errores,
    datos: {
      perfilId: b.perfilId ?? null,
      id: b.id ?? null,
      alimentoId: b.alimentoId,
      nombreAlimento: nombreAlimento.slice(0, 80),
      cantidad: cantidadValida(b.cantidad) ? Math.round(b.cantidad * 1000) / 1000 : b.cantidad,
      unidad: b.unidad,
      destino: b.destino,
      fecha: fecha && !Number.isNaN(fecha.getTime()) ? fecha.toISOString() : null
    }
  };
}

module.exports = {
  validarAlimento, validarMovimiento, validarRegistro, validarIngreso, validarIngresoFirebase, validarPerfil,
  esUuid, UNIDADES, UBICACIONES, DESTINOS
};
