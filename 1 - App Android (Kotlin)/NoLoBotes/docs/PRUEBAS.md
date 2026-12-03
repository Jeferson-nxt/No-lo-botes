# Verificación y guía de evidencias

## Estado (versión 0.3.0, 18/10/2026)

Mismo entorno que la 0.2.0 (JDK 21, SDK 35, Gradle 8.11.1, emulador Android 15 API 35), más el servidor `NoLoBotes_Servidor` (Node.js 24, PostgreSQL 16) corriendo en la PC.

| Tarea | Resultado |
| --- | --- |
| `testDebugUnitTest` | **32/32 aprobadas** |
| `connectedDebugAndroidTest` | **11/11 aprobadas** en el emulador API 35 (incluye la migración 2→3 y 6 de sincronización) |
| `npm test` (servidor) | **18/18 aprobadas** contra PostgreSQL (base `nolobotes_test`) |
| Recorrido con el servidor real | TC-19 a TC-30 hechos en el emulador, con 20 capturas en `../NOLOBOTES DOCUMENTACIÓN/Capturas app 0.3.0/` |

**Hallazgos corregidos durante el recorrido.**
- Con modo avión la tarjeta seguía diciendo "Respaldado": `onLost` consultaba `activeNetwork`, que en ese instante aún devuelve la red que se pierde. Ahora `onLost` emite "sin red" directamente.
- Un JSON mal formado se informaba como "sin conexión": Gson lanza `MalformedJsonException`, que es una `IOException`. Ahora se distingue, también en las recetas.

## Estado anterior (versión 0.2.0, 14/10/2026)

Ejecutado con JDK 21, SDK Android 35 y Gradle 8.11.1. Las pruebas en dispositivo se corrieron en un emulador Android 15 (API 35, x86_64).

| Tarea | Resultado |
| --- | --- |
| `assembleDebug` | Compila |
| `testDebugUnitTest` | **24/24 aprobadas** |
| `connectedDebugAndroidTest` | **4/4 aprobadas** en el emulador API 35 (Room real, retiro parcial, caché de recetas, migración 1→2) |
| Recorrido manual en el emulador | 12 de 18 casos hechos a mano y 2 cubiertos por pruebas automáticas (tabla de abajo). Capturas en `../NOLOBOTES DOCUMENTACIÓN/Capturas app 0.2.0/` |
| Teléfono real y TalkBack | Pendiente |

**Hallazgo durante el recorrido.**
- El botón flotante "Registrar" no tenía nombre accesible: uiautomator lo marcaba NAF, así que TalkBack solo diría "Botón".
- Se corrigió con `contentDescription = "Registrar alimento"`.
- Además, en tema oscuro los íconos de la barra de estado quedaban oscuros sobre fondo oscuro. Ahora las barras del sistema siguen el tema de la app.

No marques como aprobada una prueba que no hayas ejecutado. Las capturas de evidencia deben ser reales.

## Pruebas automatizadas

| Archivo | Pruebas | Qué verifica |
| --- | --- | --- |
| `FoodValidatorTest` | 5 | RN-02/03: cantidad positiva y finita, coma decimal, fechas válidas y en orden, catálogos, límites de vencimiento |
| `FoodFormViewModelTest` | 3 | Datos inválidos no llegan al repositorio; un doble toque no duplica; el atajo "vence en 7 días" cuenta desde el ingreso |
| `InventoryViewModelTest` | 4 | Orden, resumen (total / vencidos / urgentes), filtros "Por vencer" y ubicación; el diálogo de retiro valida antes de llamar al repositorio; al abrir consulta el servidor sin duplicar solicitudes; eliminar pide confirmación y muestra lo que respondió el servidor |
| `ServerApiTest` | 3 | Retrofit contra MockWebServer: métodos, rutas y JSON de POST/PUT/DELETE/GET; 400, 404, 409 y 500 con el mensaje del servidor; tiempo agotado, servidor apagado y JSON inválido |
| `SyncRulesTest` | 3 | Los 5 estados de la tarjeta del servidor; mensajes con método y código HTTP; qué problemas se reintentan |
| `DomainRulesTest` | 6 | RN-14 retiro parcial; resto sin errores de coma flotante; % aprovechado (ODS 12.3); avisos según 48/24 h; texto de la notificación; formato de cantidades |
| `MealDbRecipeRepositoryTest` | 8 | REST con MockWebServer: GET con query traducida, JSON 200, `meals:null`, 404/429/500/503, sin red con y sin caché, JSON inválido, detalle y lectura desde caché; traductor (plurales, tildes, frases) |
| `InventoryPersistenceTest` (dispositivo) | 3 | Room real: guardar, reabrir, editar, retiro parcial y total, rechazo de exceso, caché de recetas que conserva instrucciones |
| `MigrationTest` (dispositivo) | 2 | BD v1 → v2 sin pérdidas (ahora admite varios movimientos); BD v2 → v3: los retiros antiguos quedan pendientes de subir |
| `ServerSyncTest` (dispositivo) | 6 | Room real + MockWebServer: POST de un alimento nuevo, PUT y 404 → POST, retiro (PUT + POST), descarga de lo que solo tiene el servidor, pendientes sin servidor con reintento programado, reglas de eliminar |

## Recorrido manual recomendado

| ID | Acción | Resultado esperado | Emulador 14/10 |
| --- | --- | --- | --- |
| TC-01 | Primera apertura | Introducción de 3 pantallas; al final pide permiso de notificaciones | ✅ |
| TC-02 | Registrar Leche, 2 L, Refrigerador, con el botón "Vence en 1 día" | Aparece con la etiqueta "Vence pronto" en ámbar; el resumen muestra 1 por vencer | ✅ |
| TC-03 | Cerrar forzadamente y abrir | Leche sigue; no vuelve a mostrar la introducción | ✅ |
| TC-04 | Modo avión y registrar Arroz | Registro y consulta sin red | ⏳ |
| TC-05 | "Usar / retirar" Leche: 0,5 como "Usado en receta" | Quedan 1.5 L; mensaje inferior; en Impacto aparece el movimiento | ✅ |
| TC-06 | Retirar 5 L de Leche | Error "Solo tienes 1.5 disponible"; no cambia nada | ✅ (prueba instrumentada) |
| TC-07 | Retirar el resto como "Desperdiciado" | Sale del inventario; en Impacto, barra roja y % aprovechado actualizado | ⏳ |
| TC-08 | Tocar "Recetas" en una tarjeta de Pollo | Abre Recetas con "Pollo" y muestra resultados con foto | ✅ (desde el chip de sugerencia) |
| TC-09 | Abrir una receta y luego activar modo avión y abrirla otra vez | Se ve igual, con el aviso "Guardada en tu teléfono" | ✅ |
| TC-10 | Modo avión y buscar "pollo" otra vez | Aviso "Sin conexión: mostrando la última búsqueda guardada" | ✅ |
| TC-11 | Modo avión y buscar un ingrediente nunca buscado | Mensaje de sin conexión, sin cierre de la app | ✅ |
| TC-12 | Ajustes → "Probar conexión" | `GET /filter.php?i=chicken · Código: 200 · N ms` | ✅ 200 · 311 ms |
| TC-13 | Ajustes → "Probar aviso ahora" con un alimento que vence mañana | Notificación "1 alimento por vencer — Mañana: …" | ✅ |
| TC-14 | Desactivar los avisos y reiniciar | El switch sigue apagado (DataStore) | ⏳ |
| TC-15 | Cambiar tema/orden y reiniciar | Se conservan (DataStore) | ✅ |
| TC-16 | Ocultar el consejo y reiniciar | Sigue oculto (SharedPreferences) | ✅ |
| TC-17 | Instalar 0.1.0, registrar datos, instalar 0.2.0 encima | Los datos siguen (migración 1→2) | ✅ (MigrationTest) |
| TC-18 | Texto grande + TalkBack en Inventario y en el diálogo de retiro | Todo es alcanzable; cada opción se anuncia como un botón de opción | ⏳ (se corrigió el botón sin nombre) |

## Recorrido con el servidor (0.3.0)

Con `npm run db:reiniciar` y `npm start` en `NoLoBotes_Servidor`. La consola del servidor muestra cada solicitud.

| ID | Acción | Resultado esperado | Emulador 18/10 |
| --- | --- | --- | --- |
| TC-19 | Abrir el inventario con el servidor encendido | Baja los 6 alimentos de ejemplo; "Respaldado en el servidor"; mensaje "(GET 200)" | ✅ captura 01 |
| TC-20 | Registrar Queso fresco | Mensaje "se respaldó en el servidor (POST 201)"; aparece en PostgreSQL | ✅ capturas 02-03 |
| TC-21 | Editar cantidad y ubicación | "(PUT 200)" y el cambio en PostgreSQL | ✅ capturas 04-05 |
| TC-22 | Eliminar con la papelera | Confirmación; "Cancelar" no envía nada; "Eliminar" → "(DELETE 200)" | ✅ capturas 06-07 |
| TC-23 | Retirar 0,5 kg de Tomate | "(PUT 200 · POST 201)"; el retiro aparece en `movimientos` | ✅ captura 08 |
| TC-24 | Eliminar Tomate (tiene retiros) | El diálogo explica la regla; no se envía el DELETE | ✅ captura 09 |
| TC-25 | Detener el servidor y tocar Sincronizar | "Sin conexión con el servidor" y "Reintentar"; la app no se bloquea | ✅ captura 10 |
| TC-26 | Registrar con el servidor detenido | Se guarda con "Por subir" y "1 cambio guardado en el teléfono" | ✅ captura 11 |
| TC-27 | Eliminar con el servidor detenido | No se borra; el diálogo muestra "No se pudo conectar…" | ✅ captura 12 |
| TC-28 | Reiniciar el servidor | Se sube solo lo pendiente (WorkManager o Reintentar): "(POST 201)" | ✅ captura 13 |
| TC-29 | Ajustes → servidor: conexión, 404, 400, timeout | 200 con la base OK; 404 y 400 con el mensaje del servidor; "tardó demasiado" a los 15 s | ✅ capturas 14-17 |
| TC-30 | Modo avión en el inventario | "Sin conexión a Internet"; al quitarlo sincroniza solo | ✅ captura 18 |

## Recorrido de geolocalización (0.4.0)

Emulador Android 15 (API 35), sin clave de Google Maps. La ubicación simulada se deja en el sistema con
`LocationProviderTest` (`adb emu geo fix` no alimenta este AVD).

| ID | Acción | Resultado esperado | Emulador 31/10 |
| --- | --- | --- | --- |
| TC-31 | Abrir Cerca por primera vez | Aviso de privacidad antes de cualquier permiso; Android sigue con el permiso en `granted=false` | ✅ captura 01 |
| TC-32 | Tocar "Usar mi ubicación" | Aparece el diálogo del sistema con "Approximate" preseleccionado | ✅ captura 02 |
| TC-33 | Conceder "While using the app" | "Ubicación aproximada (… m), solo en este teléfono" y la lista ordenada por distancia | ✅ captura 03 |
| TC-34 | Filtro de 2 km | Solo los puntos a 2 km o menos (5 de 12), del más cercano al más lejano | ✅ captura 04 |
| TC-35 | Filtro "Todos" | Los 12 puntos, de 610 m a 11,0 km | ✅ captura 05 |
| TC-36 | Buscar "comedor" | Solo los comedores populares | ✅ captura 06 |
| TC-37 | Ajustes → apagar "Usar mi ubicación" y volver a Cerca | Vuelve el aviso de privacidad, desaparecen las distancias y los radios quedan desactivados | ✅ capturas 07 y 08 |
| TC-38 | Aceptar el aviso y negar el permiso del sistema | Tarjeta "Falta el permiso de Android" con "Conceder permiso"; la lista sigue completa, sin distancias | ✅ captura 09 |
| TC-39 | "Cómo llegar" en un punto | Se abre Google Maps con ese destino | ✅ (el intent `geo:` resuelve a `com.google.android.apps.maps`) |
| TC-40 | Ver el mapa renderizado | Mapa con un marcador por punto | ⏳ falta la clave de Google Maps |

**Para repetir la prueba de ubicación en dispositivo:**

```powershell
.\gradlew.bat connectedDebugAndroidTest --tests "com.nolobotes.LocationProviderTest"
```

La prueba concede sola `android:mock_location` y abre `MainActivity`, porque desde Android 10 una app en
segundo plano no recibe ubicación.

## Cómo correr las pruebas instrumentadas

Con un emulador abierto (Device Manager → API 26 o superior) o con un teléfono con depuración USB:

```powershell
.\gradlew.bat connectedDebugAndroidTest
```

El informe queda en `app/build/reports/androidTests/connected/index.html`.
