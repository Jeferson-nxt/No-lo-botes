// Contraseñas y tokens de sesión con el módulo crypto de Node.js: no se agregan dependencias.
const crypto = require("node:crypto");
const { promisify } = require("node:util");

const scrypt = promisify(crypto.scrypt);
const N = 65536;
const R = 8;
const P = 1;
const LARGO = 32;

const opciones = (n, r, p) => ({ N: n, r, p, maxmem: 256 * n * r });

/** Guarda sal y parámetros junto al resultado: se pueden subir después sin invalidar las claves antiguas. */
async function cifrarClave(clave) {
  const sal = crypto.randomBytes(16);
  const hash = await scrypt(clave.normalize("NFKC"), sal, LARGO, opciones(N, R, P));
  return `scrypt$${N}$${R}$${P}$${sal.toString("base64")}$${hash.toString("base64")}`;
}

async function verificarClave(clave, guardado) {
  const partes = String(guardado).split("$");
  if (partes.length !== 6 || partes[0] !== "scrypt") return false;
  const [, n, r, p, sal, esperado] = partes;
  const bytesEsperados = Buffer.from(esperado, "base64");
  const hash = await scrypt(clave.normalize("NFKC"), Buffer.from(sal, "base64"), bytesEsperados.length,
    opciones(Number(n), Number(r), Number(p)));
  return crypto.timingSafeEqual(hash, bytesEsperados);
}

let ficticia;

/** Un correo que no existe tarda lo mismo que una clave equivocada: la respuesta no revela qué correos están registrados. */
async function gastarTiempoDeVerificacion(clave) {
  ficticia ??= cifrarClave(crypto.randomBytes(16).toString("hex"));
  await verificarClave(clave, await ficticia);
}

const generarToken = () => crypto.randomBytes(32).toString("base64url");

/** En la base solo queda el SHA-256 del token: una copia de la tabla no sirve para entrar. */
const hashDeToken = (token) => crypto.createHash("sha256").update(token).digest("hex");

module.exports = { cifrarClave, verificarClave, gastarTiempoDeVerificacion, generarToken, hashDeToken };
