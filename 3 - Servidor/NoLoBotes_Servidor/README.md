# NoLoBotes – Servidor REST

Node.js + Express 5 + PostgreSQL. Respalda el inventario de alimentos de la app Android NoLoBotes (0.3.0): CRUD de alimentos, registro de retiros y el indicador de impacto (ODS 12.3). La app guarda primero en el teléfono (Room) y sincroniza con este servidor cuando hay conexión.

## Requisitos

- Node.js 20.12 o superior (probado con 24.14).
- PostgreSQL 13 o superior (probado con 16). En esta PC corre como servicio de Windows desde `D:\PostgreSQL`.

## Ejecución

1. Abrir esta carpeta en una terminal.
2. `npm install` (solo la primera vez).
3. `npm run db:crear`: crea la base `nolobotes`, sus tablas, las categorías, la familia de prueba y 7 alimentos de ejemplo. Se puede repetir sin duplicar datos. Sobre una base anterior a la 1.1.0, agrega las cuentas familiares y conserva lo que había.
4. `npm start`. Para recargar al editar el código: `npm run dev`.
5. Queda en `http://localhost:3000/api`. Desde el emulador Android: `http://10.0.2.2:3000/api/`.

**Cuenta de prueba** (solo con los ejemplos): `demo@nolobotes.test` / `Demo1234`, con los perfiles Ana, Luis y Sofía.

Antes de una demostración, `npm run db:reiniciar` borra la base y la vuelve a crear con los ejemplos. Con `--sin-ejemplos` (por ejemplo `node scripts/base-de-datos.js crear --sin-ejemplos`) solo quedan las categorías.

Si PostgreSQL usa otro usuario, contraseña o puerto, copiar `.env.example` como `.env` y ajustar `PGUSER`, `PGPASSWORD`, `PGHOST`, `PGPORT` y `PGDATABASE`.

**Teléfono físico por USB:** `adb reverse tcp:3000 tcp:3000` y compilar la app con `-Pnolobotes.servidor=http://localhost:3000/api/`. El servidor escucha solo en `127.0.0.1`: no queda expuesto en la red WiFi.

## Endpoints

| Método | Ruta | Operación |
| --- | --- | --- |
| GET | /api/estado | Salud del servicio y de la base (200 o 503) |
| GET | /api/categorias | Catálogo de categorías |
| POST | /api/auth/registro | Crear la cuenta de una familia y su primer perfil (201) |
| POST | /api/auth/ingreso | Iniciar sesión: devuelve el token, la familia y sus perfiles |
| POST | /api/auth/firebase | Entrar con Firebase Authentication: cambia el ID token por la misma sesión (200, o 201 la primera vez) |
| GET | /api/auth/sesion | Familia y perfiles de la sesión actual |
| POST | /api/auth/salir | Cerrar la sesión de este teléfono |
| GET | /api/perfiles | Listar los integrantes |
| POST | /api/perfiles | Agregar un integrante (201) |
| GET | /api/alimentos | Listar (`?estado=todos` incluye los retirados; `?demora=ms` para probar el timeout) |
| GET | /api/alimentos/:id | Consultar uno |
| POST | /api/alimentos | Registrar (201) |
| PUT | /api/alimentos/:id | Actualizar (200) |
| DELETE | /api/alimentos/:id | Eliminar (200; 409 si tiene retiros) |
| GET | /api/alimentos/:id/foto | Descargar la foto del alimento (RF-41) |
| PUT | /api/alimentos/:id/foto | Guardar o reemplazar la foto: el cuerpo es la imagen, no JSON (máx. 2 MB, JPEG/PNG/WebP) |
| DELETE | /api/alimentos/:id/foto | Quitar la foto |
| GET | /api/movimientos | Listar retiros |
| POST | /api/movimientos | Registrar un retiro (201) |
| GET | /api/impacto | % aprovechado por mes |

Solo `/api/estado`, `/api/categorias`, registro, ingreso y el ingreso con Firebase son públicos. Las demás rutas piden `Authorization: Bearer <token>` y responden 401 sin él.

**Las fotos (RF-41)** viven en la tabla `fotos_alimento` (una por alimento, `BYTEA`, máximo 2 MB, con
el tipo de la imagen), separadas por familia como el resto y borradas con el alimento (`ON DELETE CASCADE`).
No viajan en el listado: `GET /api/alimentos` solo dice `tieneFoto` y `fotoActualizadaEn`, y la imagen se
pide aparte. No se usa Firebase Storage porque exige el plan de pago Blaze desde el 30/10/2024.

El detalle (cuerpos JSON y códigos 200/201/400/401/404/409/500/503) está en `CONTRATO_API.md`. Cada solicitud se muestra en la consola: `POST /api/alimentos → 201 (16 ms)`.

## Estructura

| Archivo / carpeta | Qué hace |
| --- | --- |
| `src/servidor.js` | Arranca Express en el puerto 3000 y cierra las conexiones con Ctrl + C |
| `src/app.js` | Crea la app: `express.json()`, registro de solicitudes, rutas en `/api`, 404 y manejo de errores |
| `src/config.js` | Puerto, host y datos de PostgreSQL desde variables de entorno (`.env` opcional) |
| `src/routes/` | Rutas de cada recurso: `alimentoRoutes`, `movimientoRoutes`, `estadoRoutes` |
| `src/controllers/` | Leen la solicitud, validan, llaman a la capa de datos y eligen el código HTTP |
| `src/validators/validaciones.js` | Mismas reglas que la app (RN-02, RN-03, catálogos, UUID, fechas) |
| `src/data/` | SQL parametrizado con `pg`: `pool.js`, `alimentoStore.js` (incluye las fotos), `movimientoStore.js`, `categoriaStore.js` |
| `src/middleware/errores.js` | JSON mal formado → 400, base caída → 503, otro error → 500 sin trazas |
| `db/01_esquema.sql` | Tablas (incluida `fotos_alimento`), restricciones CHECK, llaves foráneas, índices, disparador y vistas |
| `db/02_categorias.sql`, `db/03_ejemplos.sql` | Catálogo y datos de ejemplo (fechas relativas a hoy) |
| `scripts/base-de-datos.js` | `npm run db:crear` y `npm run db:reiniciar` |
| `src/seguridad/claves.js`, `src/middleware/autenticacion.js` | Hash de contraseñas (scrypt), tokens y verificación de la sesión |
| `test/api.test.js` | 53 pruebas de integración con `node:test`, contra la base aparte `nolobotes_test` |

## Pruebas

`npm test` borra y crea la base `nolobotes_test`, levanta el servidor en un puerto libre y prueba cada endpoint: códigos 200, 201, 400, 404 y 409, JSON mal formado, la cabecera `Location`, el disparador de `actualizadoEn`, la restricción RESTRICT al borrar y la vista de impacto. No toca la base `nolobotes` de la demostración.

`test/firebase.test.js` prueba aparte el verificador de ID token, sin base ni red: genera un par de claves RSA y comprueba qué rechaza (firma inválida, otra clave, otro proyecto, emisor falso, token vencido, `alg` distinto de RS256). **74 pruebas en total.**

## Seguridad y límites

- SQL siempre parametrizado (`$1, $2…`): el texto del cliente nunca se concatena en una consulta.
- La base valida otra vez con CHECK y llaves foráneas: es la última defensa si un cliente se salta la validación.
- Los errores no exponen trazas ni detalles internos al cliente.
- Las contraseñas se guardan con scrypt y los tokens solo como SHA-256. Cada consulta filtra por la familia de la sesión.
- Los ID token de Firebase se verifican con el módulo `crypto` de Node, sin dependencias nuevas: firma RS256 contra las claves públicas de Google y comprobación de `aud`, `iss`, `exp`, `iat` y `sub`. Lo de `aud` importa tanto como la firma: **una firma válida de otro proyecto de Firebase también es una firma válida de Google**. Para unir una cuenta de Firebase a una familia que ya existe se exige el correo verificado; si no, cualquiera podría registrarse en Firebase con el correo de otra familia. Sin `FIREBASE_PROJECT_ID`, el endpoint responde 503 en vez de aceptar un token que no puede comprobar.
- El servidor no necesita una cuenta de servicio de Firebase: solo lee las claves **públicas** de Google.
- Escucha solo en `127.0.0.1`: es un servidor de desarrollo para una PC. **Para publicarlo en Internet falta HTTPS y un límite de intentos de ingreso.**
