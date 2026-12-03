// Verificación de los ID token de Firebase Authentication con el módulo crypto de Node.js:
// no se agregan dependencias, igual que en claves.js.
//
// Un ID token es un JWT firmado por Google con RS256. Para confiar en él hay que
// comprobar la firma contra las claves públicas de Google y además cada campo:
// una firma válida de OTRO proyecto de Firebase seguiría siendo una firma válida.
//
// Reglas que exige Google (https://firebase.google.com/docs/auth/admin/verify-id-tokens):
//   alg = RS256 y kid presente en las claves públicas vigentes
//   aud = id del proyecto          iss = https://securetoken.google.com/<id del proyecto>
//   exp en el futuro               iat y auth_time en el pasado
//   sub no vacío (es el uid)
const crypto = require("node:crypto");

const CERTIFICADOS = "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com";

/** Margen para relojes desfasados: sin esto un token recién emitido puede parecer del futuro. */
const TOLERANCIA_SEGUNDOS = 60;

class ErrorFirebase extends Error {
  constructor(mensaje) {
    super(mensaje);
    this.name = "ErrorFirebase";
  }
}

const base64url = (texto) => Buffer.from(texto, "base64url");

function trozos(token) {
  if (typeof token !== "string") throw new ErrorFirebase("Falta el token de Firebase");
  const partes = token.split(".");
  if (partes.length !== 3) throw new ErrorFirebase("El token de Firebase no tiene el formato esperado");
  let encabezado;
  let cuerpo;
  try {
    encabezado = JSON.parse(base64url(partes[0]).toString("utf8"));
    cuerpo = JSON.parse(base64url(partes[1]).toString("utf8"));
  } catch {
    throw new ErrorFirebase("El token de Firebase no se pudo leer");
  }
  return { encabezado, cuerpo, firmado: `${partes[0]}.${partes[1]}`, firma: base64url(partes[2]) };
}

/**
 * Descarga las claves públicas de Google y las guarda hasta que expiran.
 * Google rota estas claves, así que no se pueden fijar en el código.
 */
function fuenteDeClavesDeGoogle({ fetchImpl = fetch } = {}) {
  let cache = null;

  return async function claves() {
    if (cache && cache.vence > Date.now()) return cache.claves;
    const respuesta = await fetchImpl(CERTIFICADOS);
    if (!respuesta.ok) throw new ErrorFirebase("No se pudieron leer las claves públicas de Google");
    const certificados = await respuesta.json();
    // Respetar el max-age de Google: son sus claves y él decide cuánto duran.
    const control = /max-age=(\d+)/.exec(respuesta.headers.get("cache-control") ?? "");
    const segundos = control ? Number(control[1]) : 3600;
    cache = { claves: certificados, vence: Date.now() + segundos * 1000 };
    return certificados;
  };
}

/**
 * Crea el verificador. `fuenteDeClaves` se puede sustituir en las pruebas por
 * un par de claves local: así se prueba la verificación de verdad, sin red.
 */
function crearVerificador({ projectId, fuenteDeClaves = fuenteDeClavesDeGoogle(), ahora = () => Date.now() } = {}) {
  if (!projectId) {
    // Sin proyecto configurado el endpoint responde 503 en vez de aceptar cualquier token.
    return { configurado: false, verificar: async () => { throw new ErrorFirebase("Firebase no está configurado en el servidor"); } };
  }

  async function verificar(token) {
    const { encabezado, cuerpo, firmado, firma } = trozos(token);

    if (encabezado.alg !== "RS256") throw new ErrorFirebase("El token de Firebase debe venir firmado con RS256");
    if (!encabezado.kid) throw new ErrorFirebase("El token de Firebase no indica con qué clave se firmó");

    const certificados = await fuenteDeClaves();
    const certificado = certificados[encabezado.kid];
    if (!certificado) throw new ErrorFirebase("El token de Firebase se firmó con una clave desconocida");

    let valida;
    try {
      valida = crypto.verify("RSA-SHA256", Buffer.from(firmado), crypto.createPublicKey(certificado), firma);
    } catch {
      throw new ErrorFirebase("No se pudo comprobar la firma del token de Firebase");
    }
    if (!valida) throw new ErrorFirebase("La firma del token de Firebase no es válida");

    // La firma solo dice que lo emitió Google; estos campos dicen que es para ESTE proyecto.
    const segundos = Math.floor(ahora() / 1000);
    if (cuerpo.aud !== projectId) throw new ErrorFirebase("El token de Firebase es de otro proyecto");
    if (cuerpo.iss !== `https://securetoken.google.com/${projectId}`) {
      throw new ErrorFirebase("El token de Firebase no lo emitió Firebase Authentication");
    }
    if (typeof cuerpo.sub !== "string" || !cuerpo.sub) throw new ErrorFirebase("El token de Firebase no identifica al usuario");
    if (typeof cuerpo.exp !== "number" || cuerpo.exp <= segundos - TOLERANCIA_SEGUNDOS) {
      throw new ErrorFirebase("El token de Firebase ya venció. Vuelve a entrar");
    }
    if (typeof cuerpo.iat !== "number" || cuerpo.iat > segundos + TOLERANCIA_SEGUNDOS) {
      throw new ErrorFirebase("El token de Firebase tiene una fecha de emisión futura");
    }
    if (cuerpo.auth_time !== undefined &&
        (typeof cuerpo.auth_time !== "number" || cuerpo.auth_time > segundos + TOLERANCIA_SEGUNDOS)) {
      throw new ErrorFirebase("El token de Firebase tiene una fecha de ingreso futura");
    }

    const correo = typeof cuerpo.email === "string" ? cuerpo.email.trim().toLowerCase() : null;
    return {
      uid: cuerpo.sub,
      correo,
      // Solo un correo verificado por Firebase sirve para unir con una cuenta que ya existe:
      // sin esto, cualquiera podría registrarse en Firebase con el correo de otra familia.
      correoVerificado: cuerpo.email_verified === true,
      nombre: typeof cuerpo.name === "string" && cuerpo.name.trim() ? cuerpo.name.trim() : null,
      proveedor: cuerpo.firebase?.sign_in_provider ?? null
    };
  }

  return { configurado: true, verificar };
}

module.exports = { crearVerificador, fuenteDeClavesDeGoogle, ErrorFirebase, CERTIFICADOS, TOLERANCIA_SEGUNDOS };
