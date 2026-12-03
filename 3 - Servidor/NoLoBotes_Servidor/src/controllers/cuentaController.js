const store = require("../data/cuentaStore");
const config = require("../config");
const { validarRegistro, validarIngreso, validarIngresoFirebase, validarPerfil } = require("../validators/validaciones");
const { cifrarClave, verificarClave, gastarTiempoDeVerificacion, generarToken, hashDeToken } = require("../seguridad/claves");
const { crearVerificador, ErrorFirebase } = require("../seguridad/firebase");

function rechazar(res, errores) {
  return res.status(400).json({ error: errores.join(". "), detalles: errores });
}

function publica({ id, nombre, correo }) {
  return { id, nombre, correo };
}

async function nuevaSesion(familia) {
  const token = generarToken();
  await store.abrirSesion(familia.id, hashDeToken(token));
  return token;
}

/** La misma respuesta que /auth/ingreso: así la app no distingue cómo entró. */
async function responderConSesion(res, codigo, familia) {
  return res.status(codigo).json({
    token: await nuevaSesion(familia),
    familia: publica(familia),
    perfiles: await store.listarPerfiles(familia.id)
  });
}

// El verificador se crea una sola vez; las pruebas lo sustituyen con usarVerificadorDeFirebase.
let verificadorFirebase = null;
const obtenerVerificador = () =>
  (verificadorFirebase ??= crearVerificador({ projectId: config.firebase.projectId }));

/** Solo para las pruebas: inyecta un verificador con claves locales, sin salir a la red. */
function usarVerificadorDeFirebase(verificador) {
  verificadorFirebase = verificador;
}

// POST /api/auth/registro  (crea la familia, su primer perfil y una sesión)
const registrar = async (req, res) => {
  const { errores, datos } = validarRegistro(req.body);
  if (errores.length) return rechazar(res, errores);
  const claveHash = await cifrarClave(datos.clave);
  try {
    const { familia, perfiles } = await store.registrarFamilia({ ...datos, claveHash });
    return res.status(201).json({ token: await nuevaSesion(familia), familia, perfiles });
  } catch (err) {
    if (err.code === "23505") return res.status(409).json({ error: "Ya existe una familia con ese correo" });
    throw err;
  }
};

// POST /api/auth/ingreso  (el mismo mensaje si falla el correo o la contraseña)
const ingresar = async (req, res) => {
  const { errores, datos } = validarIngreso(req.body);
  if (errores.length) return rechazar(res, errores);
  const familia = await store.buscarPorCorreo(datos.correo);
  if (!familia) await gastarTiempoDeVerificacion(datos.clave);
  if (!familia || !(await verificarClave(datos.clave, familia.claveHash))) {
    return res.status(401).json({ error: "Correo o contraseña incorrectos" });
  }
  return res.status(200).json({
    token: await nuevaSesion(familia),
    familia: publica(familia),
    perfiles: await store.listarPerfiles(familia.id)
  });
};

/** Un nombre que la base acepte: no vacío y dentro del límite de la columna. */
const acotar = (valor, limite, respaldo) => {
  const limpio = (valor || "").trim().slice(0, limite).trim();
  return limpio || respaldo;
};

// POST /api/auth/firebase  (entrar con Firebase Authentication; devuelve la misma sesión que /auth/ingreso)
//
// Tres caminos: la cuenta ya está vinculada, hay que unirla a una familia que existe,
// o es la primera entrada y se crea la familia. La identidad la afirma el ID token
// firmado por Google: del cuerpo solo se usan los nombres sugeridos.
const ingresarConFirebase = async (req, res) => {
  const { errores, datos } = validarIngresoFirebase(req.body);
  if (errores.length) return rechazar(res, errores);

  const verificador = obtenerVerificador();
  if (!verificador.configurado) {
    return res.status(503).json({
      error: "Este servidor no tiene Firebase configurado. Entra con tu correo y contraseña"
    });
  }

  let identidad;
  try {
    identidad = await verificador.verificar(datos.idToken);
  } catch (err) {
    if (err instanceof ErrorFirebase) return res.status(401).json({ error: err.message });
    throw err;
  }

  // 1) Ya vinculada: el camino normal desde la segunda entrada.
  const vinculada = await store.buscarPorUidFirebase(identidad.uid);
  if (vinculada) return responderConSesion(res, 200, vinculada);

  // La familia se identifica por su correo, así que una cuenta anónima no sirve.
  if (!identidad.correo) {
    return res.status(400).json({
      error: "Tu cuenta de Firebase no tiene un correo y la familia se identifica por el suyo"
    });
  }
  if (identidad.correo.length > 120) {
    return res.status(400).json({ error: "El correo de tu cuenta de Firebase es demasiado largo" });
  }

  // 2) Ya hay una familia con ese correo: se une solo si Firebase verificó el correo.
  //    Sin esa comprobación, cualquiera podría registrarse en Firebase con el correo
  //    de otra familia y quedarse con su inventario.
  const existente = await store.buscarPorCorreo(identidad.correo);
  if (existente) {
    if (!identidad.correoVerificado) {
      return res.status(409).json({
        error: "Ya existe una familia con ese correo. Verifica tu correo en Firebase o entra con tu contraseña"
      });
    }
    const unida = await store.vincularFirebase(existente.id, identidad.uid);
    if (!unida) {
      return res.status(409).json({ error: "Esa familia ya está vinculada a otra cuenta de Firebase" });
    }
    return responderConSesion(res, 200, unida);
  }

  // 3) Primera entrada: familia nueva, sin contraseña propia.
  const sugerido = acotar(identidad.nombre || identidad.correo.split("@")[0], 30, "Integrante");
  try {
    const { familia, perfiles } = await store.registrarFamiliaConFirebase({
      nombreFamilia: acotar(datos.nombreFamilia || `Familia ${sugerido}`, 60, "Mi familia"),
      correo: identidad.correo,
      uid: identidad.uid,
      nombrePerfil: acotar(datos.nombrePerfil, 30, sugerido)
    });
    return res.status(201).json({ token: await nuevaSesion(familia), familia, perfiles });
  } catch (err) {
    if (err.code === "23505") return res.status(409).json({ error: "Ya existe una familia con ese correo" });
    throw err;
  }
};

// GET /api/auth/sesion  (la familia y sus perfiles; la app lo usa al abrirse)
const obtenerSesion = async (req, res) =>
  res.status(200).json({ familia: publica(req.familia), perfiles: await store.listarPerfiles(req.familia.id) });

// POST /api/auth/salir  (invalida el token de este teléfono)
const salir = async (req, res) => {
  await store.cerrarSesion(req.tokenHash);
  return res.status(200).json({ mensaje: "Sesión cerrada" });
};

// GET /api/perfiles
const obtenerPerfiles = async (req, res) => res.status(200).json(await store.listarPerfiles(req.familia.id));

// POST /api/perfiles  (agrega un integrante a la familia)
const crearPerfil = async (req, res) => {
  const { errores, datos } = validarPerfil(req.body);
  if (errores.length) return rechazar(res, errores);
  try {
    return res.status(201).json(await store.crearPerfil(req.familia.id, datos.nombre));
  } catch (err) {
    if (err.code === "23505") return res.status(409).json({ error: `Ya hay un perfil llamado ${datos.nombre}` });
    throw err;
  }
};

module.exports = {
  registrar, ingresar, ingresarConFirebase, obtenerSesion, salir, obtenerPerfiles, crearPerfil,
  usarVerificadorDeFirebase
};
