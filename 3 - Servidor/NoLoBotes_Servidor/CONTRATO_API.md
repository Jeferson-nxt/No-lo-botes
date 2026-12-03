# Contrato de API REST: NoLoBotes

**Backend:** Node.js + Express 5 + PostgreSQL, carpeta `NoLoBotes_Servidor`.
**Para qué:** respaldar el inventario de alimentos del teléfono (RF-24). La app guarda primero en Room (funciona sin conexión) y después sincroniza con este servidor.

| Dónde se usa | URL base |
| --- | --- |
| Desde la PC (navegador, Postman, curl) | `http://localhost:3000/api/` |
| Desde el emulador Android | `http://10.0.2.2:3000/api/` (configurada en `BuildConfig.SERVER_BASE_URL`) |
| Desde un teléfono por USB | `adb reverse tcp:3000 tcp:3000` y `http://localhost:3000/api/` |

**Formato:** las solicitudes y respuestas son JSON (`Content-Type: application/json`), con nombres en camelCase iguales a los DTO de Kotlin (`ServerDtos.kt`).

**Errores:** siempre con esta forma. `detalles` aparece solo en los 400 de validación.

```json
{ "error": "Mensaje comprensible para el usuario", "detalles": ["..."] }
```

Ningún error devuelve trazas técnicas. El 500 responde solo `"Error interno del servidor"` y el detalle queda en la consola del servidor.

## Cuenta familiar y sesión

Una familia tiene un correo, un perfil por integrante y una credencial: su contraseña,
Firebase Authentication o las dos. Los datos de cada familia están separados.

**Públicas:** `GET /api/estado`, `GET /api/categorias`, `POST /api/auth/registro`,
`POST /api/auth/ingreso` y `POST /api/auth/firebase`.

**Todas las demás** piden esta cabecera:

```
Authorization: Bearer <token>
```

Sin token, o con uno vencido o cerrado, responden **401** `{ "error": "Tu sesión terminó. Inicia sesión otra vez" }`. Una sesión sin usar durante 90 días se vence; cada uso renueva el plazo.

| Método | Endpoint | Cuerpo | Éxito | Errores |
| --- | --- | --- | --- | --- |
| POST | `/api/auth/registro` | `nombreFamilia`, `correo`, `clave`, `nombrePerfil` | **201** con sesión | 400, 409 (correo ya registrado) |
| POST | `/api/auth/ingreso` | `correo`, `clave` | 200 con sesión | 400, 401 (`"Correo o contraseña incorrectos"`) |
| POST | `/api/auth/firebase` | `idToken` y, opcionales, `nombreFamilia` y `nombrePerfil` | 200 con sesión, o **201** la primera vez | 400, 401 (token no válido), 409 (correo sin verificar o familia ya vinculada), 503 (sin Firebase en el servidor) |
| GET | `/api/auth/sesion` | — | 200, sin `token` | 401 |
| POST | `/api/auth/salir` | — | 200 | 401 |
| GET | `/api/perfiles` | — | 200 + lista | 401 |
| POST | `/api/perfiles` | `nombre` | **201** | 400, 401, 409 (nombre repetido) |

Respuesta con sesión:

```json
{
  "token": "texto aleatorio",
  "familia": { "id": "uuid", "nombre": "Familia Demo", "correo": "demo@nolobotes.test" },
  "perfiles": [{ "id": "uuid", "nombre": "Ana" }]
}
```

### POST /api/auth/firebase

Entrar con Firebase Authentication. El cuerpo lleva el **ID token** que devuelve el SDK
de Firebase en el teléfono; el servidor comprueba su firma RS256 contra las claves
públicas de Google y que `aud` e `iss` sean de **este** proyecto —una firma válida de
otro proyecto de Firebase también es una firma válida—. La respuesta es la misma que la
de `/api/auth/ingreso`: a partir de ahí la app no distingue cómo entró la familia.

Tres caminos:

| Situación | Respuesta |
| --- | --- |
| El `uid` ya está vinculado a una familia | 200 con su sesión |
| Hay una familia con ese correo y Firebase lo verificó (`email_verified`) | 200; la cuenta de Firebase queda vinculada y la contraseña sigue sirviendo |
| No existe ninguna familia con ese correo | **201**; se crea la familia y su primer perfil, sin contraseña propia |

Se niega si el correo no está verificado (409), si la familia ya está vinculada a otro
`uid` (409), si la cuenta de Firebase no tiene correo (400) o si el servidor no tiene
`FIREBASE_PROJECT_ID` (503). Verificar el correo importa: sin eso, cualquiera podría
registrarse en Firebase con el correo de otra familia y quedarse con su inventario.

**Reglas:** `clave` de 8 a 128 caracteres; `nombreFamilia` hasta 60; `nombrePerfil` y `nombre` hasta 30; `correo` hasta 120.

**Quién hizo qué.** `perfilId` es opcional. Si se envía y no pertenece a la familia, responde 400 `"El perfil no pertenece a esta familia"`.

## Modelo `Alimento`

| Campo | Tipo | Obligatorio | Regla |
| --- | --- | --- | --- |
| `id` | UUID (texto) | No en POST | Lo genera el teléfono para poder registrar sin conexión. Si no se envía, lo genera PostgreSQL. |
| `categoriaId` | entero | Sí | 1 Frutas, 2 Verduras, 3 Lácteos, 4 Carnes, 5 Granos, 6 Otros |
| `categoria` | texto | Solo respuesta | Nombre de la categoría |
| `nombre` | texto | Sí | De 1 a 80 caracteres (se recortan espacios) |
| `cantidad` | número | Sí | Mayor que 0 (RN-02). Se redondea a 3 decimales |
| `unidad` | texto | Sí | `unidad`, `kg`, `g`, `L` o `ml` |
| `ubicacion` | texto | Sí | `Despensa`, `Refrigerador` o `Congelador` |
| `fechaIngreso` | texto `AAAA-MM-DD` | Sí | Fecha válida del calendario |
| `fechaVencimiento` | texto `AAAA-MM-DD` | Sí | Igual o posterior al ingreso (RN-03) |
| `activo` | booleano | No | `false` si ya salió del inventario. Por defecto `true` |
| `perfilId` | UUID | No | Solo en POST: quién lo registra. PUT no cambia el autor |
| `registradoPorId`, `registradoPor` | UUID, texto | Solo respuesta | `null` en lo anterior a las cuentas familiares |
| `creadoEn`, `actualizadoEn` | ISO 8601 | Solo respuesta | `actualizadoEn` lo pone un disparador de PostgreSQL en cada UPDATE |
| `tieneFoto` | booleano | Solo respuesta | `true` si el alimento tiene foto (RF-41). La imagen **no** viaja en el listado |
| `fotoActualizadaEn` | ISO 8601 | Solo respuesta | Cuándo se guardó la foto por última vez. `null` si no tiene |

## Modelo `Movimiento` (retiro)

| Campo | Tipo | Obligatorio | Regla |
| --- | --- | --- | --- |
| `id` | UUID | No | Lo genera el teléfono |
| `alimentoId` | UUID | Sí | Debe existir en `alimentos` |
| `nombreAlimento` | texto | Sí | Nombre al momento del retiro |
| `cantidad` | número | Sí | Mayor que 0 |
| `unidad` | texto | Sí | Mismo catálogo que el alimento |
| `destino` | texto | Sí | `CONSUMIDO`, `USADO`, `REGALADO` o `DESPERDICIADO` |
| `fecha` | ISO 8601 | Sí | Momento del retiro, por ejemplo `2026-10-18T15:30:00.000Z` |
| `perfilId` | UUID | No | Quién hizo el retiro |
| `perfil` | texto | Solo respuesta | Nombre del integrante. `null` en lo anterior a las cuentas familiares |

## Endpoints

| Método | Endpoint | Operación | Éxito | Errores |
| --- | --- | --- | --- | --- |
| GET | `/api/estado` | Salud del servicio y de la base | 200 | 503 (sin base de datos) |
| GET | `/api/categorias` | Catálogo de categorías | 200 | 503 |
| GET | `/api/alimentos` | Listar (por defecto, solo activos) | 200 + lista | 400, 503 |
| GET | `/api/alimentos/:id` | Consultar uno | 200 | 400 (id mal formado), 404 |
| POST | `/api/alimentos` | Registrar | **201** + `Location` | 400, 409 (id repetido) |
| PUT | `/api/alimentos/:id` | Reemplazar el estado completo | 200 | 400, 404 |
| DELETE | `/api/alimentos/:id` | Eliminar un registro hecho por error | 200 | 400, 404, 409 (tiene retiros) |
| GET | `/api/alimentos/:id/foto` | Descargar la foto (RF-41) | 200 + la imagen | 400, 404 (sin foto) |
| PUT | `/api/alimentos/:id/foto` | Guardar o reemplazar la foto | 200 | 400 (vacía), 404, 413 (>2 MB), 415 (tipo no admitido) |
| DELETE | `/api/alimentos/:id/foto` | Quitar la foto | 200 | 400, 404 (sin foto) |
| GET | `/api/movimientos` | Listar retiros (opcional `?alimentoId=`) | 200 | 400 |
| POST | `/api/movimientos` | Registrar un retiro | **201** | 400, 404 (alimento inexistente), 409 (id repetido) |
| GET | `/api/impacto` | % aprovechado por mes (vista `v_impacto_mensual`) | 200 | 503 |

Las rutas de alimentos, movimientos e impacto también responden **401** sin una sesión válida.

Cualquier otra ruta responde 404 `{ "error": "Ruta no encontrada: GET /api/..." }`. Un JSON mal formado responde 400 `{ "error": "El cuerpo de la solicitud no es un JSON válido" }`.

### GET /api/estado

**200 OK:**

```json
{ "servicio": "NoLoBotes API", "version": "1.0.0", "estado": "OK", "baseDeDatos": "OK",
  "alimentosActivos": 6, "hora": "2026-10-19T04:02:10.694Z" }
```

**503** si PostgreSQL no responde: `"estado": "SIN_BASE_DE_DATOS"`, `"baseDeDatos": "NO DISPONIBLE"`.

### GET /api/alimentos

**Parámetros (opcionales):**
- `estado=activos` (por defecto) o `estado=todos`. La app usa `todos` al sincronizar, para conocer también los retirados.
- `demora=ms`: retrasa la respuesta hasta 30 000 ms. Sirve para demostrar el tiempo de espera de la app, que corta a los 15 s.

**200 OK** (orden: vencimiento más cercano primero, RN-05):

```json
[
  { "id": "7f1c2a10-0001-4a8e-9b1a-000000000002", "categoriaId": 3, "categoria": "Lácteos",
    "nombre": "Yogur natural", "cantidad": 1, "unidad": "L", "ubicacion": "Refrigerador",
    "fechaIngreso": "2026-10-10", "fechaVencimiento": "2026-10-17", "activo": true,
    "creadoEn": "2026-10-19T04:22:29.000Z", "actualizadoEn": "2026-10-19T04:22:29.000Z" }
]
```

Si no hay alimentos responde `[]`.

### POST /api/alimentos

Cuerpo:

```json
{ "id": "f04da5d2-1e37-4949-a4ab-50536506c6d9", "categoriaId": 3, "nombre": "Queso fresco", "cantidad": 0.5,
  "unidad": "kg", "ubicacion": "Refrigerador", "fechaIngreso": "2026-10-18", "fechaVencimiento": "2026-10-25",
  "activo": true }
```

**201 Created**, con la cabecera `Location: /api/alimentos/f04da5d2-…` y el alimento completo (incluye `categoria`, `creadoEn`, `actualizadoEn`).

**400 Bad Request** (un mensaje por regla incumplida):

```json
{ "error": "El nombre es obligatorio. La cantidad debe ser un número mayor que cero. El vencimiento no puede ser anterior al ingreso",
  "detalles": ["El nombre es obligatorio", "La cantidad debe ser un número mayor que cero",
               "El vencimiento no puede ser anterior al ingreso"] }
```

**400** si la categoría no existe: `{ "error": "No existe la categoría 99" }`.
**409 Conflict** si el id ya existe: `{ "error": "Ya existe un alimento con id f04da5d2-…" }`. La app lo trata como "ya estaba" y envía un PUT.

### PUT /api/alimentos/:id

- **Cuerpo:** los mismos campos que en POST, sin `id` (va en la ruta). Si se envía `id` y no coincide con el de la ruta → 400.
- Reemplaza el estado completo: datos, cantidad que queda y `activo`. Así se sube una edición o el efecto de un retiro.
- **200 OK:** el alimento actualizado.
- **404 Not Found:** `{ "error": "No existe un alimento con id …" }`. La app lo vuelve a crear con POST (el teléfono es la fuente de verdad).

### DELETE /api/alimentos/:id

- **200 OK:** `{ "mensaje": "Alimento \"Queso fresco\" eliminado", "id": "f04da5d2-…" }`
- **404 Not Found:** ya no existía (la app igual lo quita del teléfono).
- **409 Conflict:** `{ "error": "El alimento tiene retiros registrados: no se puede eliminar, solo retirar" }`. Lo impide la llave foránea `ON DELETE RESTRICT` de `movimientos`.

**Regla de negocio (RN-20):** eliminar es solo para registros hechos por error. Si el alimento tiene retiros, la app **no envía** el DELETE y muestra: *"«Tomate» tiene retiros registrados. Usa «Usar / retirar» para sacarlo: así su historial sigue contando en tu impacto."* Sin conexión tampoco se borra: la app solo lo quita del teléfono cuando el servidor confirma.

### Fotos del alimento (RF-41)

La foto es lo único que **no** viaja como JSON: el cuerpo son los bytes de la imagen.
Cada foto pertenece a una familia, igual que el alimento, y se borra sola si el alimento
se elimina (`ON DELETE CASCADE`).

**PUT /api/alimentos/:id/foto** — guarda o reemplaza la foto.

- **Cabecera:** `Content-Type: image/jpeg`, `image/png` o `image/webp`.
- **Cuerpo:** los bytes de la imagen. Máximo **2 MB** (la app la reduce a 1024 px antes de subirla).
- **200 OK:** `{ "mensaje": "Foto guardada", "id": "…", "bytes": 48213 }`
- **400** si llegó vacía · **404** si no existe el alimento · **413** si pasa de 2 MB ·
  **415** `{ "error": "El tipo de la foto debe ser uno de: image/jpeg, image/png, image/webp" }`

**GET /api/alimentos/:id/foto** — devuelve la imagen con su `Content-Type`,
`Cache-Control: private, max-age=86400` y `Last-Modified`. **404** `{ "error": "Ese alimento no tiene foto" }`.

La app añade `?v=<fotoActualizadaEn en milisegundos>` para que, al reemplazar la foto,
el teléfono pida la nueva en vez de servir la anterior desde su caché.

**DELETE /api/alimentos/:id/foto** — **200** `{ "mensaje": "Foto eliminada", "id": "…" }`, **404** si no tenía.

### POST /api/movimientos

Cuerpo:

```json
{ "id": "3b9e5c20-0002-4c7d-8e2f-0000000000c3", "alimentoId": "7f1c2a10-0001-4a8e-9b1a-000000000003",
  "nombreAlimento": "Tomate", "cantidad": 0.5, "unidad": "kg", "destino": "USADO",
  "fecha": "2026-10-19T04:27:00.000Z" }
```

**201 Created** con el retiro. **404** si el alimento no existe. **409** si el id ya estaba (la app lo da por subido). **400** si el destino o la cantidad no son válidos.

### GET /api/impacto

```json
[ { "mes": "2026-10", "retiros": 3, "aprovechados": 2, "desperdiciados": 1, "porcentajeAprovechado": 67 } ]
```

## Cómo los usa la app

| Momento | Solicitudes |
| --- | --- |
| Abrir el inventario, deslizar hacia abajo o tocar Sincronizar | `GET /alimentos?estado=todos`, luego los POST/PUT pendientes, `GET /movimientos` y los POST de retiros pendientes |
| Registrar un alimento | `POST /alimentos` (201) |
| Editar un alimento | `PUT /alimentos/:id` (200) |
| Retirar todo o una parte | `PUT /alimentos/:id` con la cantidad que queda y `POST /movimientos` (201) |
| Eliminar (con confirmación) | `DELETE /alimentos/:id` (200) |
| Ajustes → Servidor NoLoBotes | `GET /estado`, `GET /alimentos/{id inexistente}` (404), `POST /alimentos` inválido (400), `GET /alimentos?demora=25000` (timeout) |

## Códigos y mensajes en la app

| Código o situación | Mensaje que ve el usuario |
| --- | --- |
| 200 / 201 | «Queso fresco» se respaldó en el servidor (POST 201). |
| 400 | El texto de `error` del servidor y el código, por ejemplo "El nombre es obligatorio (400)." |
| 404 | "No existe un alimento con id … (404)." En la sincronización, el alimento se vuelve a subir. |
| 409 | El texto del servidor; en DELETE, el diálogo explica que tiene retiros. |
| 500 | "Error interno del servidor (500)." |
| 503 | El texto de `error` del servidor y el código. Sin cuerpo: "La base de datos no está disponible. Intenta en un momento (503)." En `/api/auth/firebase`, "Este servidor no tiene Firebase configurado…". |
| Tiempo agotado (15 s) | "El servidor tardó demasiado en responder." |
| Servidor apagado | "No se pudo conectar con el servidor NoLoBotes." + cambios pendientes |
| Sin red en el teléfono | "Sin conexión a Internet." |
| JSON inválido | "El servidor devolvió datos no válidos." |
