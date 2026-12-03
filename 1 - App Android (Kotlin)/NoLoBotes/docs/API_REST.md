# Servicios web y API REST

NoLoBotes consume dos servicios web con el mismo cliente Retrofit:

1. **TheMealDB** (público, HTTPS, solo GET) para las **recomendaciones de consumo**: recetas con los alimentos que vencen antes. Solo viaja el ingrediente buscado.
2. **Servidor NoLoBotes** (propio, desde la 0.3.0) para **respaldar el inventario**: CRUD con GET, POST, PUT y DELETE. Ver la sección "Servidor propio" más abajo y `../NoLoBotes_Servidor/CONTRATO_API.md`.

`data/remote/RetrofitClient.kt` centraliza la configuración: un solo OkHttpClient (tiempos máximos de 10, 15 y 20 s y registro de solicitudes en debug) y el convertidor Gson.

## Conceptos aplicados (TheMealDB)

| Concepto | En el proyecto |
| --- | --- |
| Servicio web | TheMealDB, servidor público HTTPS con datos de recetas |
| API REST | Recursos identificados por URL y consultados con métodos HTTP |
| Endpoint | URL base + ruta + parámetros, por ejemplo `GET /api/json/v1/1/filter.php?i=chicken` |
| JSON | Formato de la respuesta. Gson lo convierte en DTO y el repositorio lo pasa al modelo de dominio |
| DTO | `MealsDto<T>`, `MealSummaryDto`; el detalle se lee como mapa (`strIngredient1..20`) |
| Código HTTP | Se lee siempre. Un 2xx no basta: también se valida el contenido (`meals` puede ser `null`) |
| Cliente | Retrofit 2.11 + OkHttp: tiempos de conexión 10 s, lectura 15 s, total 20 s. Solo HTTPS |

URL base, definida en `app/build.gradle.kts` como `BuildConfig.RECIPES_BASE_URL`: `https://www.themealdb.com/api/json/v1/1/`. La clave `1` es la de prueba, que el proveedor permite para desarrollo y uso educativo.

## Endpoints usados

| Método | Endpoint | Para qué | Respuesta |
| --- | --- | --- | --- |
| GET | `filter.php?i={ingrediente}` | Buscar recetas con un ingrediente | `{"meals":[{"idMeal","strMeal","strMealThumb","strArea","strCountry"}]}` o `{"meals":null}` |
| GET | `lookup.php?i={id}` | Detalle de una receta | `{"meals":[{... "strInstructions", "strIngredient1".."20", "strMeasure1".."20"}]}` |

El ingrediente se traduce antes de enviarlo (`IngredientTranslator`): "Pechugas de pollo" → `chicken_breast`, "Limones" → `lime`, "Champiñones" → `mushrooms`. El mapa tiene 94 términos en español que apuntan a 72 ingredientes de la API. Los 72 se comprobaron contra la API el 14/10/2026 y todos devuelven recetas.

Ejemplo real (14/10/2026), en `docs/examples/recipes-response.json`. `strArea` puede venir `null`; entonces se usa `strCountry`:

```json
{"meals":[{"strMeal":"Belgian Waterzooi Chicken","strMealThumb":"https://www.themealdb.com/images/media/meals/nmxec11782498644.jpg","idMeal":"53466","strArea":null,"strCountry":"Belgium"}]}
```

## Códigos de respuesta y cómo se tratan

| Código | Significado | En la app |
| --- | --- | --- |
| 200 | OK | Mapear JSON a dominio y guardar en caché Room |
| 200 con `meals:null` | Sin resultados | Lista vacía con un mensaje de sugerencia |
| 400 / 422 | Solicitud inválida | "La solicitud no es válida (400)" |
| 401 / 403 | Sin autorización | "El servicio rechazó el acceso" |
| 404 | No existe | "No se encontró el recurso (404)" |
| 408 | Tiempo agotado | "El servicio tardó demasiado" |
| 429 | Demasiadas solicitudes | "Intenta en un momento"; no se reintenta en bucle |
| 5xx | Error del servidor | Se muestra la última búsqueda guardada, si existe |
| Sin respuesta (IOException) | Sin red | Igual que 5xx: caché o mensaje claro |
| JSON inválido | Contenido roto | Error controlado; la app no se cierra |

La lógica está en `MealDbRecipeRepository` y `HttpErrors`.

**Ajustes → "Probar conexión"** hace una llamada real y muestra el método, el endpoint, el código y los milisegundos. Sirve como evidencia en la exposición.

## Servidor propio NoLoBotes (0.3.0)

Backend en `../NoLoBotes_Servidor` (Node.js + Express 5 + PostgreSQL). URL base en `BuildConfig.SERVER_BASE_URL`: `http://10.0.2.2:3000/api/` desde el emulador. Se cambia sin tocar el código con `-Pnolobotes.servidor=...` al compilar.

### Arquitectura Retrofit

| Pieza | Archivo | Qué hace |
| --- | --- | --- |
| Configuración central | `data/remote/RetrofitClient.kt` | URL base, OkHttpClient único, tiempos máximos, Gson, registro en debug |
| Interfaz de servicios | `data/remote/server/NoLoBotesApiService.kt` | `@GET`, `@POST`, `@PUT`, `@DELETE`, `@Path`, `@Query`, `@Body`; todas `suspend` y con `Response<T>` |
| DTO | `data/remote/server/ServerDtos.kt` | La forma exacta del JSON: `AlimentoDto`, `AlimentoRequest`, `MovimientoDto`, `ErrorDto`… |
| Manejo de respuestas | `data/remote/server/ApiResult.kt` | `apiCall { }` convierte respuesta o excepción en `Success`, `HttpError` o `Failure` |
| Mapeo | `data/remote/server/ServerMappers.kt` | Room ↔ JSON; descarta lo que no cumple las reglas de la app |
| Repositorio | `data/repository/ServerSyncRepository.kt` | Coordina Room con el servidor: sincroniza, elimina y hace el diagnóstico |
| ViewModel | `InventoryViewModel`, `FoodFormViewModel`, `SettingsViewModel` | Lanzan las corrutinas y exponen el estado como `StateFlow` |
| Conectividad | `data/network/AndroidConnectivityObserver.kt` | `Flow<Boolean>` con `ConnectivityManager`; al volver la red, sincroniza |
| Segundo plano | `data/sync/SyncWorker.kt` | WorkManager reintenta con red y espera creciente si el servidor no respondió |

**Por qué no se bloquea la pantalla:** las funciones de la interfaz son `suspend`. El ViewModel las llama dentro de `viewModelScope.launch` (o el repositorio en su `CoroutineScope` de aplicación). Retrofit hace la llamada en un hilo de OkHttp y la corrutina continúa cuando llega la respuesta.

### Endpoints que usa la app

| Método | Endpoint | Cuándo | Éxito |
| --- | --- | --- | --- |
| GET | `alimentos?estado=todos` | Al abrir el inventario, al deslizar o al tocar Sincronizar | 200 |
| POST | `alimentos` | Alimento nuevo (con el UUID del teléfono) | 201 |
| PUT | `alimentos/{id}` | Alimento editado o retirado (estado completo) | 200 |
| DELETE | `alimentos/{id}` | Eliminar con confirmación (solo sin retiros) | 200 |
| GET | `movimientos` | En cada sincronización | 200 |
| POST | `movimientos` | Cada retiro pendiente | 201 |
| GET | `estado` | Ajustes → Probar conexión | 200 |

### Sincronización (el teléfono es la fuente de verdad)

1. Cada cambio se guarda primero en Room con `syncState`: `LOCAL` (falta POST), `PENDIENTE` (falta PUT) o `SINCRONIZADO`.
2. `GET alimentos`: baja lo que solo tiene el servidor. Lo que el servidor perdió (por ejemplo, tras `npm run db:reiniciar`) se marca para volver a subir.
3. Sube los pendientes. **POST 409** → ya estaba: se hace PUT. **PUT 404** → el servidor lo perdió: se hace POST.
4. `GET movimientos` y POST de los retiros pendientes. **POST 409** → ya estaba.
5. Solo se marca `SINCRONIZADO` lo que el servidor confirmó, y solo si no cambió mientras viajaba la solicitud (mismo `updatedAt`).
6. Si falla la red, el servidor o hay un 5xx, se detiene, conserva lo pendiente y programa un reintento con WorkManager.

### Estados de la tarjeta del servidor (`ServerUiState`)

| Estado | Cuándo | Qué se ve |
| --- | --- | --- |
| Cargando (`Syncing`) | Hay una sincronización en curso | Barra de progreso, indicador de deslizar; el botón desaparece (no hay envíos duplicados) |
| Éxito (`Synced`) | El servidor confirmó todo | "Respaldado en el servidor · N alimentos · hora" y mensaje con método y código (POST 201, PUT 200…) |
| Error (`Error`) | 5xx, 4xx, tiempo agotado o JSON inválido | Mensaje del servidor con su código y "Reintentar" |
| Sin conexión (`Offline`) | Sin red en el teléfono o servidor apagado | "Sin conexión con el servidor" + cuántos cambios esperan; "Reintentar" |
| Vacío (`Empty`) | Ni el servidor ni el teléfono tienen alimentos | "Aún no hay alimentos respaldados" |

### Errores tratados

| Situación | Cómo se detecta | Mensaje |
| --- | --- | --- |
| 400 | `HttpError(400)` | El `error` del servidor, por ejemplo "El nombre es obligatorio (400)." |
| 404 | `HttpError(404)` | "No existe un alimento con id … (404)." En la sincronización se vuelve a subir |
| 409 | `HttpError(409)` | En DELETE: tiene retiros. En POST: ya estaba |
| 500 / 503 | `HttpError(5xx)` | "Error interno del servidor (500)." / "La base de datos no está disponible… (503)." |
| Tiempo agotado | `InterruptedIOException` | "El servidor tardó demasiado en responder." |
| Servidor apagado | `IOException` | "No se pudo conectar con el servidor NoLoBotes." |
| Teléfono sin red | `ConnectivityObserver` | "Sin conexión a Internet." |
| JSON inválido | `MalformedJsonException` / `JsonSyntaxException` | "El servidor devolvió datos no válidos." |

La autenticación queda pendiente (RF-23): el servidor es de desarrollo y escucha solo en la PC. No se usa PATCH porque el PUT envía el estado completo, también la cantidad que queda tras un retiro.

## Pruebas

`MealDbRecipeRepositoryTest` usa **MockWebServer**, un servidor HTTP local que solo existe durante la prueba. Verifica:
- método GET y ruta con query traducida;
- JSON 200 y `meals:null`;
- códigos 404, 429, 500 y 503;
- caída de red con caché y sin caché;
- JSON inválido (con su propio mensaje, no "sin conexión");
- detalle con pares ingrediente/medida;
- que la segunda lectura del detalle sale de caché, sin pedirla otra vez.

`ServerApiTest` (JVM) prueba la interfaz del servidor propio: métodos, rutas y JSON de POST, PUT, DELETE y GET; los códigos 400, 404, 409 y 500 con el mensaje del servidor; el tiempo agotado, el servidor apagado y el JSON inválido.

`ServerSyncTest` (dispositivo) prueba la sincronización con Room real: POST de un alimento nuevo, PUT de una edición y 404 → POST, PUT + POST de un retiro, descarga de lo que solo tiene el servidor, cambios pendientes sin servidor y las reglas de eliminar.

En el servidor, `npm test` corre 18 pruebas de integración contra PostgreSQL.
