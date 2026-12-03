// Pruebas del verificador de ID token de Firebase. No necesitan PostgreSQL ni red:
// se genera un par de claves RSA local y se firman tokens como lo haría Google.
//
// Lo que se prueba no es "¿acepta un token bueno?" sino sobre todo qué RECHAZA:
// una firma válida de otro proyecto de Firebase sigue siendo una firma válida, así
// que comprobar aud e iss es tan importante como comprobar la firma.
const { describe, it } = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("node:crypto");

const { crearVerificador, ErrorFirebase } = require("../src/seguridad/firebase");

const PROYECTO = "nolobotes-pruebas";
const KID = "clave-de-prueba";
const AHORA = Date.UTC(2026, 10, 11, 12, 0, 0); // 11/11/2026, fijo: la prueba no caduca

const { publicKey, privateKey } = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 });
const otro = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 });

const pem = (clave) => clave.export({ type: "spki", format: "pem" });

/** crypto.createPublicKey acepta certificado X.509 o clave pública en PEM: aquí basta la clave. */
const claves = { [KID]: pem(publicKey) };
const fuenteDeClaves = async () => claves;

const b64 = (objeto) => Buffer.from(JSON.stringify(objeto)).toString("base64url");

/** Arma y firma un ID token como el que emite Firebase Authentication. */
function token({ clave = privateKey, kid = KID, alg = "RS256", firmar = true, ...reclamos } = {}) {
  const segundos = Math.floor(AHORA / 1000);
  const cuerpo = {
    iss: `https://securetoken.google.com/${PROYECTO}`,
    aud: PROYECTO,
    sub: "uid-de-la-familia",
    iat: segundos - 60,
    auth_time: segundos - 60,
    exp: segundos + 3600,
    email: "familia@ejemplo.com",
    email_verified: true,
    firebase: { sign_in_provider: "password" },
    ...reclamos
  };
  // kid: null arma un encabezado sin kid. No vale pasar undefined: el valor por
  // defecto del parámetro se aplica justo a undefined y devolvería el kid válido.
  const encabezado = { alg, ...(kid === null ? {} : { kid }), typ: "JWT" };
  const firmado = `${b64(encabezado)}.${b64(cuerpo)}`;
  const firma = firmar
    ? crypto.sign("RSA-SHA256", Buffer.from(firmado), clave).toString("base64url")
    : Buffer.from("firma-inventada").toString("base64url");
  return `${firmado}.${firma}`;
}

const verificador = crearVerificador({ projectId: PROYECTO, fuenteDeClaves, ahora: () => AHORA });

/** Comprueba que verificar() rechaza, y que lo hace con ErrorFirebase (→ 401, no 500). */
async function rechaza(valor, textoEsperado) {
  await assert.rejects(() => verificador.verificar(valor), (err) => {
    assert.ok(err instanceof ErrorFirebase, `esperaba ErrorFirebase y llegó ${err.name}`);
    assert.match(err.message, textoEsperado);
    return true;
  });
}

describe("verificador de ID token de Firebase", () => {
  it("acepta un token bien firmado y devuelve la identidad", async () => {
    const identidad = await verificador.verificar(token());
    assert.deepEqual(identidad, {
      uid: "uid-de-la-familia",
      correo: "familia@ejemplo.com",
      correoVerificado: true,
      nombre: null,
      proveedor: "password"
    });
  });

  it("normaliza el correo a minúsculas y sin espacios", async () => {
    const identidad = await verificador.verificar(token({ email: "  Familia@Ejemplo.COM " }));
    assert.equal(identidad.correo, "familia@ejemplo.com");
  });

  it("toma el nombre cuando viene", async () => {
    const identidad = await verificador.verificar(token({ name: "  Familia Pérez  " }));
    assert.equal(identidad.nombre, "Familia Pérez");
  });

  it("un correo sin verificar se reporta como no verificado", async () => {
    const identidad = await verificador.verificar(token({ email_verified: false }));
    assert.equal(identidad.correoVerificado, false);
  });

  it("email_verified ausente no se toma por verificado", async () => {
    const identidad = await verificador.verificar(token({ email_verified: undefined }));
    assert.equal(identidad.correoVerificado, false);
  });

  it("rechaza una firma que no corresponde", () => rechaza(token({ firmar: false }), /firma/i));

  it("rechaza un token firmado con otra clave privada", () =>
    rechaza(token({ clave: otro.privateKey }), /firma/i));

  it("rechaza una clave desconocida (kid que no está en las de Google)", () =>
    rechaza(token({ kid: "otra-clave" }), /clave desconocida/i));

  it("rechaza alg distinto de RS256, incluso con el cuerpo intacto", () =>
    rechaza(token({ alg: "HS256" }), /RS256/));

  it("rechaza un token sin kid", () => rechaza(token({ kid: null }), /con qué clave/i));

  // El caso importante: el token es auténtico y la firma es de Google, pero es de otra app.
  it("rechaza un token de otro proyecto de Firebase", () =>
    rechaza(token({ aud: "otro-proyecto" }), /otro proyecto/i));

  it("rechaza un emisor que no es Firebase Authentication", () =>
    rechaza(token({ iss: "https://securetoken.google.com/otro-proyecto" }), /no lo emitió/i));

  it("rechaza un token vencido", () =>
    rechaza(token({ exp: Math.floor(AHORA / 1000) - 3600 }), /venció/i));

  it("acepta un token recién vencido dentro de la tolerancia de reloj", async () => {
    const identidad = await verificador.verificar(token({ exp: Math.floor(AHORA / 1000) - 30 }));
    assert.equal(identidad.uid, "uid-de-la-familia");
  });

  it("rechaza una fecha de emisión futura", () =>
    rechaza(token({ iat: Math.floor(AHORA / 1000) + 3600 }), /futura/i));

  it("rechaza un auth_time futuro", () =>
    rechaza(token({ auth_time: Math.floor(AHORA / 1000) + 3600 }), /futura/i));

  it("rechaza un token sin sub (sin usuario)", () =>
    rechaza(token({ sub: "" }), /no identifica/i));

  it("rechaza algo que no es un JWT", async () => {
    await rechaza("no-es-un-token", /formato/i);
    await rechaza("a.b.c", /no se pudo leer/i);
    await rechaza(undefined, /Falta el token/i);
  });

  it("sin projectId no verifica nada: el endpoint debe responder 503", async () => {
    const sinConfigurar = crearVerificador({ projectId: null });
    assert.equal(sinConfigurar.configurado, false);
    await assert.rejects(() => sinConfigurar.verificar(token()), ErrorFirebase);
  });
});

describe("caché de las claves públicas de Google", () => {
  const { fuenteDeClavesDeGoogle } = require("../src/seguridad/firebase");

  const respuesta = (cuerpo, cacheControl) => ({
    ok: true,
    json: async () => cuerpo,
    headers: { get: () => cacheControl }
  });

  it("no vuelve a descargar las claves mientras siguen vigentes", async () => {
    let llamadas = 0;
    const fuente = fuenteDeClavesDeGoogle({
      fetchImpl: async () => {
        llamadas += 1;
        return respuesta({ [KID]: pem(publicKey) }, "public, max-age=3600");
      }
    });
    await fuente();
    await fuente();
    assert.equal(llamadas, 1, "las claves se piden una sola vez");
  });

  it("si Google responde con error, no se inventa una respuesta", async () => {
    const fuente = fuenteDeClavesDeGoogle({ fetchImpl: async () => ({ ok: false }) });
    await assert.rejects(fuente, ErrorFirebase);
  });
});
