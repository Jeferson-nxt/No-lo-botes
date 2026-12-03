// Pruebas de integración: servidor Express real + PostgreSQL real, en una base aparte (nolobotes_test)
// que se borra y se vuelve a crear en cada corrida. Ejecutar con: npm test
process.env.PGDATABASE = "nolobotes_test";

const { describe, it, before, after } = require("node:test");
const assert = require("node:assert/strict");
const { randomUUID } = require("node:crypto");
const { prepararBase } = require("../scripts/base-de-datos");
const { crearApp } = require("../src/app");
const { pool } = require("../src/data/pool");

let servidor;
let base;
let tokenDemo;

const DEMO = { correo: "demo@nolobotes.test", clave: "Demo1234" };
const ANA = "b0b0b0b0-0003-4f00-8a00-000000000001";
const LUIS = "b0b0b0b0-0003-4f00-8a00-000000000002";

async function api(metodo, ruta, cuerpo, { crudo = false, token = tokenDemo } = {}) {
  const opciones = { method: metodo, headers: {} };
  if (token) opciones.headers.Authorization = `Bearer ${token}`;
  if (cuerpo !== undefined) {
    opciones.headers["Content-Type"] = "application/json";
    opciones.body = crudo ? cuerpo : JSON.stringify(cuerpo);
  }
  const res = await fetch(base + ruta, opciones);
  const texto = await res.text();
  return { status: res.status, body: texto ? JSON.parse(texto) : null, headers: res.headers };
}

const alimento = (extra = {}) => ({
  categoriaId: 3, nombre: "Leche fresca", cantidad: 1.5, unidad: "L", ubicacion: "Refrigerador",
  fechaIngreso: "2026-10-18", fechaVencimiento: "2026-10-25", ...extra
});

before(async () => {
  await prepararBase({ nombre: "nolobotes_test", reiniciar: true });
  servidor = crearApp({ registrar: false }).listen(0, "127.0.0.1");
  await new Promise((listo) => servidor.once("listening", listo));
  base = `http://127.0.0.1:${servidor.address().port}/api`;
  tokenDemo = (await api("POST", "/auth/ingreso", DEMO, { token: null })).body.token;
});

after(async () => {
  await new Promise((listo) => servidor.close(listo));
  await pool.end();
});

describe("consultas (GET)", () => {
  it("estado: responde 200 con la base conectada", async () => {
    const { status, body } = await api("GET", "/estado");
    assert.equal(status, 200);
    assert.equal(body.baseDeDatos, "OK");
    assert.equal(body.alimentosActivos, 6);
  });

  it("categorías: las 6 de la app", async () => {
    const { body } = await api("GET", "/categorias");
    assert.deepEqual(body.map((c) => c.id), [1, 2, 3, 4, 5, 6]);
  });

  it("alimentos: activos por vencimiento; con estado=todos incluye los retirados", async () => {
    const activos = await api("GET", "/alimentos");
    assert.equal(activos.status, 200);
    assert.equal(activos.body.length, 6);
    assert.equal(activos.body[0].nombre, "Yogur natural");   // el vencido va primero (RN-05)
    const fechas = activos.body.map((a) => a.fechaVencimiento);
    assert.deepEqual(fechas, [...fechas].sort());
    const todos = await api("GET", "/alimentos?estado=todos");
    assert.equal(todos.body.length, 7);
    assert.equal((await api("GET", "/alimentos?estado=otro")).status, 400);
  });

  it("demora: retrasa la respuesta para probar el tiempo de espera de la app", async () => {
    const inicio = Date.now();
    const { status } = await api("GET", "/alimentos?demora=150");
    assert.equal(status, 200);
    assert.ok(Date.now() - inicio >= 140);
  });

  it("id inexistente → 404 e id mal formado → 400", async () => {
    assert.equal((await api("GET", `/alimentos/${randomUUID()}`)).status, 404);
    assert.equal((await api("GET", "/alimentos/abc")).status, 400);
  });
});

describe("CRUD de alimentos", () => {
  const id = randomUUID();

  it("POST con el id del teléfono → 201, Location y el alimento completo", async () => {
    const { status, body, headers } = await api("POST", "/alimentos", alimento({ id }));
    assert.equal(status, 201);
    assert.equal(headers.get("location"), `/api/alimentos/${id}`);
    assert.equal(body.id, id);
    assert.equal(body.categoria, "Lácteos");
    assert.equal(body.cantidad, 1.5);
    assert.equal(body.fechaIngreso, "2026-10-18");   // DATE sin corrimiento de zona horaria
    assert.equal(body.activo, true);
    assert.deepEqual((await api("GET", `/alimentos/${id}`)).body, body);
  });

  it("POST repetido con el mismo id → 409", async () => {
    assert.equal((await api("POST", "/alimentos", alimento({ id }))).status, 409);
  });

  it("POST con datos inválidos → 400 con un detalle por regla", async () => {
    const { status, body } = await api("POST", "/alimentos", alimento({
      nombre: " ", cantidad: 0, unidad: "litros", fechaVencimiento: "2026-10-01" }));
    assert.equal(status, 400);
    assert.equal(body.detalles.length, 4);
    assert.match(body.error, /nombre es obligatorio/);
  });

  it("POST con una categoría que no existe → 400", async () => {
    const { status, body } = await api("POST", "/alimentos", alimento({ categoriaId: 99 }));
    assert.equal(status, 400);
    assert.match(body.error, /categoría 99/);
  });

  it("POST con JSON mal formado → 400 sin trazas", async () => {
    const { status, body } = await api("POST", "/alimentos", "{nombre:", { crudo: true });
    assert.equal(status, 400);
    assert.deepEqual(body, { error: "El cuerpo de la solicitud no es un JSON válido" });
  });

  it("PUT reemplaza el estado y la base actualiza actualizadoEn", async () => {
    const antes = (await api("GET", `/alimentos/${id}`)).body;
    const { status, body } = await api("PUT", `/alimentos/${id}`, alimento({ cantidad: 0.75, ubicacion: "Congelador" }));
    assert.equal(status, 200);
    assert.equal(body.cantidad, 0.75);
    assert.equal(body.ubicacion, "Congelador");
    assert.ok(new Date(body.actualizadoEn) > new Date(antes.actualizadoEn));
  });

  it("PUT de un id inexistente → 404 y con id distinto en el cuerpo → 400", async () => {
    assert.equal((await api("PUT", `/alimentos/${randomUUID()}`, alimento())).status, 404);
    assert.equal((await api("PUT", `/alimentos/${id}`, alimento({ id: randomUUID() }))).status, 400);
  });

  it("DELETE → 200 y luego 404", async () => {
    const otro = randomUUID();
    await api("POST", "/alimentos", alimento({ id: otro, nombre: "Registro por error" }));
    const borrado = await api("DELETE", `/alimentos/${otro}`);
    assert.equal(borrado.status, 200);
    assert.deepEqual(borrado.body, { mensaje: 'Alimento "Registro por error" eliminado', id: otro });
    assert.equal((await api("DELETE", `/alimentos/${otro}`)).status, 404);
  });
});

describe("retiros (movimientos)", () => {
  const alimentoId = randomUUID();
  const movimientoId = randomUUID();
  const retiro = (extra = {}) => ({
    id: movimientoId, alimentoId, nombreAlimento: "Queso", cantidad: 0.25, unidad: "kg", destino: "CONSUMIDO",
    fecha: "2026-10-18T15:30:00.000Z", ...extra
  });

  before(async () => {
    await api("POST", "/alimentos", alimento({ id: alimentoId, nombre: "Queso", unidad: "kg", cantidad: 0.5 }));
  });

  it("POST → 201; repetido → 409; de un alimento inexistente → 404", async () => {
    const { status, body } = await api("POST", "/movimientos", retiro());
    assert.equal(status, 201);
    assert.equal(body.destino, "CONSUMIDO");
    assert.equal((await api("POST", "/movimientos", retiro())).status, 409);
    assert.equal((await api("POST", "/movimientos", retiro({ id: randomUUID(), alimentoId: randomUUID() }))).status, 404);
  });

  it("destino desconocido → 400", async () => {
    assert.equal((await api("POST", "/movimientos", retiro({ id: randomUUID(), destino: "VENDIDO" }))).status, 400);
  });

  it("un alimento con retiros no se puede borrar → 409 (RESTRICT en la base)", async () => {
    const { status, body } = await api("DELETE", `/alimentos/${alimentoId}`);
    assert.equal(status, 409);
    assert.match(body.error, /retiros registrados/);
  });

  it("GET filtra por alimento e impacto agrupa por mes", async () => {
    const { body } = await api("GET", `/movimientos?alimentoId=${alimentoId}`);
    assert.deepEqual(body.map((m) => m.id), [movimientoId]);
    const impacto = await api("GET", "/impacto");
    assert.equal(impacto.status, 200);
    assert.ok(impacto.body.every((m) => m.retiros === m.aprovechados + m.desperdiciados));
  });
});

describe("cuentas familiares", () => {
  const correo = `familia.${randomUUID()}@nolobotes.test`;
  const registro = (extra = {}) => ({
    nombreFamilia: "Familia Prueba", correo, clave: "ClaveSegura1", nombrePerfil: "Rosa", ...extra
  });
  let tokenOtra;
  let perfilOtra;
  const entrar = (cuerpo) => api("POST", "/auth/ingreso", cuerpo, { token: null });

  it("sin sesión → 401; estado y categorías siguen públicos", async () => {
    assert.equal((await api("GET", "/alimentos", undefined, { token: null })).status, 401);
    assert.equal((await api("GET", "/alimentos", undefined, { token: "token-que-no-existe-en-la-base" })).status, 401);
    assert.equal((await api("GET", "/impacto", undefined, { token: null })).status, 401);
    assert.equal((await api("GET", "/estado", undefined, { token: null })).status, 200);
    assert.equal((await api("GET", "/categorias", undefined, { token: null })).status, 200);
  });

  it("registro → 201 con token y primer perfil; la clave no se guarda en claro", async () => {
    const { status, body } = await api("POST", "/auth/registro", registro(), { token: null });
    assert.equal(status, 201);
    assert.equal(body.familia.correo, correo);
    assert.deepEqual(body.perfiles.map((p) => p.nombre), ["Rosa"]);
    assert.equal(body.familia.claveHash, undefined);
    tokenOtra = body.token;
    perfilOtra = body.perfiles[0].id;
    const { rows } = await pool.query("SELECT clave_hash FROM familias WHERE correo = $1", [correo]);
    assert.match(rows[0].clave_hash, /^scrypt\$/);
    assert.ok(!rows[0].clave_hash.includes("ClaveSegura1"));
    const sesiones = await pool.query("SELECT token_hash FROM sesiones");
    assert.ok(sesiones.rows.every((s) => s.token_hash !== tokenOtra));
  });

  it("registro: correo repetido → 409 y datos inválidos → 400", async () => {
    assert.equal((await api("POST", "/auth/registro", registro({ correo: correo.toUpperCase() }), { token: null })).status, 409);
    const { status, body } = await api("POST", "/auth/registro",
      registro({ nombreFamilia: "", correo: "sin-arroba", clave: "corta", nombrePerfil: "" }), { token: null });
    assert.equal(status, 400);
    assert.equal(body.detalles.length, 4);
  });

  it("ingreso correcto → 200; clave o correo incorrectos → 401 con el mismo mensaje", async () => {
    const bien = await entrar({ correo: correo.toUpperCase(), clave: "ClaveSegura1" });
    assert.equal(bien.status, 200);
    assert.equal(bien.body.familia.nombre, "Familia Prueba");
    const mal = await entrar({ correo, clave: "OtraClave99" });
    const nadie = await entrar({ correo: "nadie@nolobotes.test", clave: "OtraClave99" });
    assert.equal(mal.status, 401);
    assert.equal(nadie.status, 401);
    assert.deepEqual(mal.body, nadie.body);
    assert.equal((await entrar({})).status, 400);
  });

  it("perfiles: la familia suma integrantes; nombre repetido → 409", async () => {
    const nuevo = await api("POST", "/perfiles", { nombre: "Tito" }, { token: tokenOtra });
    assert.equal(nuevo.status, 201);
    assert.equal((await api("POST", "/perfiles", { nombre: " tito " }, { token: tokenOtra })).status, 409);
    assert.equal((await api("POST", "/perfiles", { nombre: "" }, { token: tokenOtra })).status, 400);
    const sesion = await api("GET", "/auth/sesion", undefined, { token: tokenOtra });
    assert.deepEqual(sesion.body.perfiles.map((p) => p.nombre), ["Rosa", "Tito"]);
  });

  it("autor: el alimento y el retiro dicen quién los hizo; un PUT no cambia quién registró", async () => {
    const id = randomUUID();
    const creado = await api("POST", "/alimentos", alimento({ id, nombre: "Queso de Ana", perfilId: ANA }));
    assert.equal(creado.body.registradoPor, "Ana");
    assert.equal(creado.body.registradoPorId, ANA);
    const editado = await api("PUT", `/alimentos/${id}`, alimento({ nombre: "Queso de Ana", cantidad: 1, perfilId: LUIS }));
    assert.equal(editado.body.registradoPor, "Ana");
    const retiro = await api("POST", "/movimientos", {
      id: randomUUID(), alimentoId: id, nombreAlimento: "Queso de Ana", cantidad: 0.5, unidad: "L", destino: "USADO",
      fecha: "2026-11-10T15:00:00.000Z", perfilId: LUIS
    });
    assert.equal(retiro.status, 201);
    assert.equal(retiro.body.perfil, "Luis");
    const lista = await api("GET", `/movimientos?alimentoId=${id}`);
    assert.equal(lista.body[0].perfilId, LUIS);
  });

  it("sin autor: los registros anteriores a las cuentas se aceptan con autor nulo", async () => {
    const { status, body } = await api("POST", "/alimentos", alimento({ id: randomUUID(), nombre: "Sin autor" }));
    assert.equal(status, 201);
    assert.equal(body.registradoPor, null);
  });

  it("aislamiento: una familia no ve ni cambia lo de otra", async () => {
    const opciones = { token: tokenOtra };
    const demoId = "7f1c2a10-0001-4a8e-9b1a-000000000003";
    assert.deepEqual((await api("GET", "/alimentos", undefined, opciones)).body, []);
    assert.deepEqual((await api("GET", "/movimientos", undefined, opciones)).body, []);
    assert.deepEqual((await api("GET", "/impacto", undefined, opciones)).body, []);
    assert.equal((await api("GET", `/alimentos/${demoId}`, undefined, opciones)).status, 404);
    assert.equal((await api("PUT", `/alimentos/${demoId}`, alimento(), opciones)).status, 404);
    assert.equal((await api("DELETE", `/alimentos/${demoId}`, undefined, opciones)).status, 404);
    assert.equal((await api("GET", `/alimentos/${demoId}`)).body.nombre, "Tomate");
  });

  it("el mismo UUID puede existir en dos familias sin chocar", async () => {
    const demoId = "7f1c2a10-0001-4a8e-9b1a-000000000003";
    const propio = await api("POST", "/alimentos", alimento({ id: demoId, nombre: "Tomate de otra casa" }), { token: tokenOtra });
    assert.equal(propio.status, 201);
    assert.equal((await api("GET", `/alimentos/${demoId}`)).body.nombre, "Tomate");
  });

  it("un perfil o alimento de otra familia no se puede usar", async () => {
    const opciones = { token: tokenOtra };
    assert.equal((await api("POST", "/alimentos", alimento({ id: randomUUID(), perfilId: ANA }), opciones)).status, 400);
    const retiro = {
      id: randomUUID(), alimentoId: "7f1c2a10-0001-4a8e-9b1a-000000000001", nombreAlimento: "Leche", cantidad: 1,
      unidad: "unidad", destino: "CONSUMIDO", fecha: "2026-11-10T15:00:00.000Z", perfilId: perfilOtra
    };
    assert.equal((await api("POST", "/movimientos", retiro, opciones)).status, 404);
    assert.equal((await api("POST", "/alimentos", alimento({ id: randomUUID(), perfilId: "abc" }), opciones)).status, 400);
  });

  it("salir invalida el token y una sesión vencida → 401", async () => {
    const dos = await entrar({ correo, clave: "ClaveSegura1" });
    assert.equal((await api("POST", "/auth/salir", {}, { token: dos.body.token })).status, 200);
    assert.equal((await api("GET", "/alimentos", undefined, { token: dos.body.token })).status, 401);
    assert.equal((await api("GET", "/alimentos", undefined, { token: tokenOtra })).status, 200);
    const tres = await entrar({ correo, clave: "ClaveSegura1" });
    await pool.query("UPDATE sesiones SET expira_en = now() - interval '1 minute' WHERE id_familia = (SELECT id_familia FROM familias WHERE correo = $1)", [correo]);
    assert.equal((await api("GET", "/alimentos", undefined, { token: tres.body.token })).status, 401);
  });
});

// La comprobación criptográfica del ID token se prueba aparte, en firebase.test.js, con
// claves RSA reales. Aquí se prueba la decisión del servidor: cuándo crea la familia,
// cuándo la une a una que ya existe y cuándo se niega.
describe("entrar con Firebase Authentication", () => {
  const { usarVerificadorDeFirebase } = require("../src/controllers/cuentaController");
  const { ErrorFirebase } = require("../src/seguridad/firebase");

  // Verificador de mentira: cada "token" es la llave de una identidad ya verificada.
  const identidades = new Map();
  const verificadorFalso = {
    configurado: true,
    verificar: async (token) => {
      const datos = identidades.get(token);
      if (!datos) throw new ErrorFirebase("La firma del token de Firebase no es válida");
      return datos;
    }
  };

  const identidad = (extra = {}) => ({
    uid: `uid-${randomUUID()}`,
    correo: `fb.${randomUUID()}@nolobotes.test`,
    correoVerificado: true,
    nombre: null,
    proveedor: "password",
    ...extra
  });

  /** Registra una identidad y devuelve el "token" con el que el verificador falso la reconoce. */
  function comoToken(datos) {
    const token = `token-${randomUUID()}`;
    identidades.set(token, datos);
    return token;
  }

  const entrarFirebase = (cuerpo) => api("POST", "/auth/firebase", cuerpo, { token: null });

  before(() => usarVerificadorDeFirebase(verificadorFalso));
  after(() => usarVerificadorDeFirebase(null));

  it("sin idToken → 400", async () => {
    const { status, body } = await entrarFirebase({});
    assert.equal(status, 400);
    assert.match(body.error, /Falta el token de Firebase/);
  });

  it("token que no se puede verificar → 401, no 500", async () => {
    const { status, body } = await entrarFirebase({ idToken: "inventado" });
    assert.equal(status, 401);
    assert.match(body.error, /firma/i);
  });

  it("primera entrada: crea la familia y su primer perfil con nombres deducidos del correo", async () => {
    const { status, body } = await entrarFirebase({
      idToken: comoToken(identidad({ correo: "los.perez@nolobotes.test" }))
    });
    assert.equal(status, 201);
    assert.equal(body.familia.correo, "los.perez@nolobotes.test");
    assert.equal(body.familia.nombre, "Familia los.perez");
    assert.deepEqual(body.perfiles.map((p) => p.nombre), ["los.perez"]);
    assert.ok(body.token);
  });

  it("respeta los nombres que propone la app", async () => {
    const { body } = await entrarFirebase({
      idToken: comoToken(identidad()), nombreFamilia: "Familia Quispe", nombrePerfil: "Rosa"
    });
    assert.equal(body.familia.nombre, "Familia Quispe");
    assert.deepEqual(body.perfiles.map((p) => p.nombre), ["Rosa"]);
  });

  it("usa el nombre de la cuenta de Firebase cuando viene", async () => {
    const { body } = await entrarFirebase({ idToken: comoToken(identidad({ nombre: "Ana Torres" })) });
    assert.equal(body.familia.nombre, "Familia Ana Torres");
    assert.deepEqual(body.perfiles.map((p) => p.nombre), ["Ana Torres"]);
  });

  it("la segunda entrada devuelve la misma familia, con 200 y un token nuevo", async () => {
    const token = comoToken(identidad());
    const primera = await entrarFirebase({ idToken: token });
    const segunda = await entrarFirebase({ idToken: token });
    assert.equal(primera.status, 201);
    assert.equal(segunda.status, 200);
    assert.equal(segunda.body.familia.id, primera.body.familia.id);
    assert.notEqual(segunda.body.token, primera.body.token);
  });

  it("el token de sesión que devuelve sirve igual que el del ingreso normal", async () => {
    const { body } = await entrarFirebase({ idToken: comoToken(identidad()) });
    const { status, body: alimentos } = await api("GET", "/alimentos", undefined, { token: body.token });
    assert.equal(status, 200);
    // Familia nueva: su inventario empieza vacío, no ve el de la familia demo.
    assert.deepEqual(alimentos, []);
  });

  it("une la cuenta de Firebase a una familia que ya tenía contraseña", async () => {
    const correo = `mixta.${randomUUID()}@nolobotes.test`;
    const conClave = await api("POST", "/auth/registro", {
      nombreFamilia: "Familia Mixta", correo, clave: "ClaveSegura1", nombrePerfil: "Luis"
    }, { token: null });
    assert.equal(conClave.status, 201);

    const conFirebase = await entrarFirebase({ idToken: comoToken(identidad({ correo })) });
    assert.equal(conFirebase.status, 200);
    assert.equal(conFirebase.body.familia.id, conClave.body.familia.id);
    // El perfil que ya existía sigue ahí: no se creó una familia aparte.
    assert.deepEqual(conFirebase.body.perfiles.map((p) => p.nombre), ["Luis"]);

    // Y la contraseña sigue sirviendo: la familia tiene ahora las dos formas de entrar.
    const otraVez = await api("POST", "/auth/ingreso", { correo, clave: "ClaveSegura1" }, { token: null });
    assert.equal(otraVez.status, 200);
  });

  it("no une nada si Firebase no verificó el correo → 409", async () => {
    const correo = `sinverificar.${randomUUID()}@nolobotes.test`;
    await api("POST", "/auth/registro", {
      nombreFamilia: "Familia Ajena", correo, clave: "ClaveSegura1", nombrePerfil: "Ana"
    }, { token: null });

    const { status, body } = await entrarFirebase({
      idToken: comoToken(identidad({ correo, correoVerificado: false }))
    });
    assert.equal(status, 409);
    assert.match(body.error, /Verifica tu correo|contraseña/i);

    // La familia sigue sin vincular: el intento no dejó rastro.
    const { rows } = await pool.query("SELECT uid_firebase FROM familias WHERE correo = $1", [correo]);
    assert.equal(rows[0].uid_firebase, null);
  });

  it("una familia ya vinculada no se deja tomar por otra cuenta de Firebase → 409", async () => {
    const correo = `unica.${randomUUID()}@nolobotes.test`;
    const primera = await entrarFirebase({ idToken: comoToken(identidad({ correo })) });
    assert.equal(primera.status, 201);

    // Otro uid con el mismo correo verificado: la familia ya tiene dueño en Firebase.
    const { status, body } = await entrarFirebase({ idToken: comoToken(identidad({ correo })) });
    assert.equal(status, 409);
    assert.match(body.error, /ya está vinculada/i);
  });

  it("una cuenta de Firebase sin correo → 400", async () => {
    const { status, body } = await entrarFirebase({
      idToken: comoToken(identidad({ correo: null, proveedor: "anonymous" }))
    });
    assert.equal(status, 400);
    assert.match(body.error, /correo/i);
  });

  it("sin Firebase configurado en el servidor → 503, y el ingreso normal sigue vivo", async () => {
    usarVerificadorDeFirebase({
      configurado: false,
      verificar: async () => { throw new ErrorFirebase("Firebase no está configurado en el servidor"); }
    });
    try {
      const { status, body } = await entrarFirebase({ idToken: "cualquiera" });
      assert.equal(status, 503);
      assert.match(body.error, /no tiene Firebase configurado/i);
      assert.equal((await api("POST", "/auth/ingreso", DEMO, { token: null })).status, 200);
    } finally {
      usarVerificadorDeFirebase(verificadorFalso);
    }
  });
});

describe("fotos de alimentos", () => {
  // PNG de 1x1 real: el servidor no interpreta la imagen, pero así la prueba usa bytes de verdad.
  const PNG = Buffer.from(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==",
    "base64");
  const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0xff, 0xd9]);
  const id = randomUUID();

  // La foto no es JSON, así que no pasa por el ayudante api().
  async function enviarFoto(idAlimento, bytes, tipo = "image/png", token = tokenDemo) {
    const res = await fetch(`${base}/alimentos/${idAlimento}/foto`, {
      method: "PUT",
      headers: { "Content-Type": tipo, ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: bytes
    });
    const texto = await res.text();
    return { status: res.status, body: texto ? JSON.parse(texto) : null };
  }

  async function descargarFoto(idAlimento, token = tokenDemo) {
    const res = await fetch(`${base}/alimentos/${idAlimento}/foto`, {
      headers: token ? { Authorization: `Bearer ${token}` } : {}
    });
    return {
      status: res.status,
      tipo: res.headers.get("content-type"),
      cache: res.headers.get("cache-control"),
      bytes: Buffer.from(await res.arrayBuffer())
    };
  }

  it("un alimento nuevo nace sin foto", async () => {
    const { body } = await api("POST", "/alimentos", alimento({ id, nombre: "Palta" }));
    assert.equal(body.tieneFoto, false);
    assert.equal(body.fotoActualizadaEn, null);
    assert.equal((await descargarFoto(id)).status, 404);
  });

  it("PUT de la foto → 200 y el alimento pasa a tenerla", async () => {
    const { status, body } = await enviarFoto(id, PNG);
    assert.equal(status, 200);
    assert.equal(body.bytes, PNG.length);
    const { body: conFoto } = await api("GET", `/alimentos/${id}`);
    assert.equal(conFoto.tieneFoto, true);
    assert.ok(conFoto.fotoActualizadaEn, "debe decir cuándo se actualizó");
  });

  it("GET devuelve los mismos bytes, con su tipo y caché privada", async () => {
    const foto = await descargarFoto(id);
    assert.equal(foto.status, 200);
    assert.equal(foto.tipo, "image/png");
    assert.match(foto.cache, /private/);
    assert.deepEqual(foto.bytes, PNG);
  });

  it("volver a enviarla la reemplaza, sin duplicar", async () => {
    assert.equal((await enviarFoto(id, JPEG, "image/jpeg")).status, 200);
    const foto = await descargarFoto(id);
    assert.equal(foto.tipo, "image/jpeg");
    assert.deepEqual(foto.bytes, JPEG);
  });

  it("un tipo que no es imagen → 415", async () => {
    const { status, body } = await enviarFoto(id, Buffer.from("hola"), "text/plain");
    assert.equal(status, 415);
    assert.match(body.error, /image\/jpeg/);
  });

  it("sobre un alimento que no existe → 404", async () => {
    assert.equal((await enviarFoto(randomUUID(), PNG)).status, 404);
  });

  it("con un id que no es UUID → 400", async () => {
    assert.equal((await enviarFoto("no-es-uuid", PNG)).status, 400);
  });

  it("sin sesión → 401", async () => {
    assert.equal((await enviarFoto(id, PNG, "image/png", null)).status, 401);
    assert.equal((await descargarFoto(id, null)).status, 401);
  });

  it("otra familia no ve la foto ni puede cambiarla", async () => {
    const otra = await api("POST", "/auth/registro", {
      nombreFamilia: "Familia Sin Fotos",
      correo: `fotos.${randomUUID()}@nolobotes.test`,
      clave: "ClaveSegura1",
      nombrePerfil: "Ajeno"
    }, { token: null });
    const ajeno = otra.body.token;
    assert.equal((await descargarFoto(id, ajeno)).status, 404);
    assert.equal((await enviarFoto(id, PNG, "image/png", ajeno)).status, 404);
    assert.deepEqual((await descargarFoto(id)).bytes, JPEG, "la nuestra sigue intacta");
  });

  it("DELETE la quita; repetirlo → 404", async () => {
    assert.equal((await api("DELETE", `/alimentos/${id}/foto`)).status, 200);
    assert.equal((await descargarFoto(id)).status, 404);
    assert.equal((await api("DELETE", `/alimentos/${id}/foto`)).status, 404);
    assert.equal((await api("GET", `/alimentos/${id}`)).body.tieneFoto, false);
  });

  it("borrar el alimento se lleva su foto", async () => {
    const otroId = randomUUID();
    await api("POST", "/alimentos", alimento({ id: otroId, nombre: "Queso" }));
    assert.equal((await enviarFoto(otroId, PNG)).status, 200);
    assert.equal((await api("DELETE", `/alimentos/${otroId}`)).status, 200);
    const quedan = await pool.query(
      "SELECT count(*)::int AS n FROM fotos_alimento WHERE id_alimento = $1", [otroId]);
    assert.equal(quedan.rows[0].n, 0, "la foto debe desaparecer con el alimento");
  });

  it("una foto enorme → 413 y no llega a la base", async () => {
    const enorme = Buffer.alloc(3 * 1024 * 1024, 7);
    assert.equal((await enviarFoto(id, enorme)).status, 413);
    assert.equal((await api("GET", `/alimentos/${id}`)).body.tieneFoto, false);
  });
});

describe("errores generales", () => {
  it("ruta inexistente → 404 en JSON", async () => {
    const { status, body } = await api("GET", "/productos");
    assert.equal(status, 404);
    assert.match(body.error, /Ruta no encontrada/);
  });
});
