# NoLoBotes — Android 0.4.0

Aplicación de **gestión de alimentos del hogar y reducción del desperdicio** (ODS 12). Proyecto académico del curso Desarrollo de Aplicaciones Móviles (UPN). La versión 0.1.0 fue la base del sprint de persistencia (Semana 7). La 0.2.0 añadió recomendaciones de consumo, avisos, retiro parcial e impacto. La 0.3.0 respalda el inventario en un **servidor propio** (Node.js + Express + PostgreSQL) con Retrofit, Kotlin Coroutines y operaciones CRUD, y muestra los estados de carga, error y conectividad. La 0.4.0 añade la pantalla **Cerca**: un mapa de Google Maps con los puntos donde donar lo que no se va a consumir, con permisos de ubicación en tiempo de ejecución y un aviso de privacidad propio.

## Abrir en Android Studio

1. Abre la carpeta `NoLoBotes` (la que contiene `settings.gradle.kts`) con **Open**.
2. Usa un Android Studio compatible con AGP 8.9.2 (Meerkat 2024.3.1 o posterior).
   - Gradle JDK: 17 o 21, en Settings → Build Tools → Gradle.
3. Instala **Android SDK Platform 35** si el SDK Manager lo pide.
4. Espera a que termine **Gradle Sync**. La primera vez necesita Internet.
5. Levanta el servidor: en `../NoLoBotes_Servidor`, `npm install`, `npm run db:crear` y `npm start` (ver su README).
6. Para ver el mapa de la pantalla Cerca, añade tu clave en `local.properties`:
   `MAPS_API_KEY=tu_clave`. Sin ella la app funciona igual y la pantalla explica cómo ponerla (ver `docs/GEOLOCALIZACION.md`).
7. Ejecuta en un emulador o teléfono con **Android 8.0 / API 26 o superior**.

Sin el servidor la app funciona igual (offline-first): los cambios quedan guardados en el teléfono con la etiqueta "Por subir" y se suben solos cuando el servidor vuelve. Las recetas usan la API pública TheMealDB.

**Teléfono físico por USB:** `adb reverse tcp:3000 tcp:3000` y compila con `.\gradlew.bat installDebug -Pnolobotes.servidor=http://localhost:3000/api/`.

## Qué hace la app

| Módulo | Qué puedes hacer |
| --- | --- |
| **Introducción** | 3 pantallas la primera vez. Al final pide permiso para los avisos. Guarda la bandera `onboarding_completed` en DataStore. |
| **Inventario** | Registrar, editar, buscar y filtrar (por vencer o por ubicación). El estado se muestra en colores con texto (vencido / hoy / pronto / con tiempo), con un resumen arriba. |
| **Respaldo en el servidor** | Tarjeta con el estado del servidor (sincronizando, respaldado, sin conexión, error, vacío) y cada alimento con "En el servidor" o "Por subir". Deslizar hacia abajo o tocar Sincronizar consulta el servidor. Eliminar (con confirmación) borra un registro hecho por error. |
| **Usar / retirar** | Retirar todo o una parte, indicando el destino: consumido, usado en receta, regalado/donado o desperdiciado. Lo que queda sigue en el inventario. |
| **Recetas** | Buscar por ingrediente; las sugerencias salen de lo que vence antes. Ver el detalle (ingredientes y preparación). La última búsqueda y las recetas abiertas se guardan para verlas sin conexión. |
| **Impacto** | % aprovechado del mes, desperdicios, barras por destino e historial completo (meta ODS 12.3). |
| **Avisos** | Notificación diaria (~9:00) de lo que vence en 48 h / 24 h, con WorkManager. Botón "Probar aviso ahora". |
| **Cerca** | Mapa de Google Maps y lista de los puntos donde donar alimentos (bancos, comedores, parroquias, mercados, compostaje y acopio), ordenados por distancia. Filtros por radio (2/5/10 km) y por tipo, búsqueda y "Cómo llegar". Pide la ubicación solo si aceptas el aviso de privacidad, y sin ella funciona igual. |
| **Ajustes** | Avisos, orden del inventario, tema oscuro, consejo inicial e interruptor de ubicación y privacidad. Prueba de conexión con TheMealDB y con el servidor NoLoBotes; en debug, pruebas de error 404, 400 y tiempo agotado. |

## Arquitectura

**Compose → ViewModel (StateFlow / UiState) → contrato Repository (domain) → Room · DataStore · SharedPreferences · Retrofit · WorkManager**

| Requisito del curso | Dónde verlo |
| --- | --- |
| Jetpack Compose + Material Design 3 | `ui/screens/`, `ui/components/`, `ui/theme/` (paleta clara/oscura propia) |
| MVVM + ViewModel + UI State | `viewmodel/`: un `XxxUiState` por pantalla, eventos como funciones |
| Repository y separación de responsabilidades | `domain/repository/` (contratos) y `data/repository/` (implementaciones) |
| SQLite con Room | `data/local/`: 6 tablas, versión 3 con migraciones 1→2 y 2→3 explícitas |
| DataStore | `LocalSettingsRepository.kt`: tema, orden, avisos 48/24 h, onboarding |
| SharedPreferences | `LegacyTipPreferences.kt`: consejo de bienvenida |
| Consumo de APIs REST con Retrofit y Coroutines | `data/remote/RetrofitClient.kt` (configuración central), `data/remote/server/NoLoBotesApiService.kt` (funciones `suspend`), `ApiResult.kt` (manejo de respuestas) |
| Operaciones CRUD | `ServerSyncRepository.kt`: GET, POST, PUT y DELETE contra `NoLoBotes_Servidor`; ver `docs/API_REST.md` |
| Estados de carga, error y conectividad | `viewmodel/ServerUiState.kt`, `data/network/AndroidConnectivityObserver.kt`, tarjeta del servidor en `InventoryScreen.kt` |
| Tareas en segundo plano | `data/alerts/` (avisos) y `data/sync/` (reintento de la sincronización con WorkManager) |
| Geolocalización y Google Maps | `ui/screens/NearbyScreen.kt` (maps-compose), `data/location/PlayServicesLocationProvider.kt`, distancias en `domain/model/Nearby.kt`; ver `docs/GEOLOCALIZACION.md` |
| Permisos en tiempo de ejecución | Notificaciones (Android 13+) y ubicación, con aviso propio antes del diálogo del sistema |
| Pruebas | `app/src/test/` (49 JVM) y `app/src/androidTest/` (13 en dispositivo) |

`AppContainer` crea las dependencias una sola vez y las inyecta a mano; no hace falta Hilt.

## Comandos (PowerShell, desde `NoLoBotes`)

```powershell
.\gradlew.bat assembleDebug               # APK en app/build/outputs/apk/debug/
.\gradlew.bat testDebugUnitTest           # 49 pruebas JVM
.\gradlew.bat connectedDebugAndroidTest   # 13 pruebas en emulador/teléfono (Room, migraciones, sincronización, ubicación)
```

## Datos y privacidad

- El inventario y el historial se guardan primero en el teléfono (`nolobotes.db`).
- Con el servidor encendido, se respaldan en PostgreSQL (`nolobotes`): nombre, cantidad, fechas, ubicación y destino de cada retiro. No se envían datos personales.
- A la API de recetas solo se envía el ingrediente buscado.
- **Ubicación:** solo se pide si la activas, se usa mientras la pantalla Cerca está abierta y vive en memoria. No se guarda en la base de datos ni se envía al servidor. Lo único que se guarda es si la activaste o no. Puedes apagarla en Ajustes.
- El servidor todavía no tiene cuenta de usuario (RF-23): es para usarlo en la propia PC, no en Internet.
- Release solo permite HTTPS; HTTP sin cifrar solo se permite hacia el servidor de la PC (`network_security_config.xml`).
- No se guardan contraseñas ni tokens.
- La fecha de vencimiento ayuda a organizarse; no certifica que un alimento sea seguro.

## Historial de versiones

| Versión | Fecha | Cambios |
| --- | --- | --- |
| 0.1.0 | 09/2026 | Base del sprint de persistencia: inventario Room, historial, DataStore (tema/orden), SharedPreferences (consejo), contrato REST propuesto. |
| 0.2.0 | 14/10/2026 | Recetas reales (TheMealDB) con caché Room, retiro parcial, avisos WorkManager, introducción, pantalla Impacto, DatePicker, filtros, migración BD 1→2 y 14 pruebas nuevas. |
| 0.4.0 | 31/10/2026 | Sprint de geolocalización: pantalla Cerca con Google Maps (maps-compose), catálogo de 12 puntos de donación de Trujillo, distancias Haversine, filtros por radio y tipo, búsqueda, "Cómo llegar" con intent `geo:`, permisos de ubicación en tiempo de ejecución con aviso de privacidad propio, interruptor en Ajustes y 19 pruebas nuevas (17 JVM y 2 en dispositivo). |
| 0.3.0 | 18/10/2026 | Servidor propio (Node.js + Express + PostgreSQL) y respaldo del inventario (RF-24): Retrofit centralizado, funciones `suspend`, CRUD (GET, POST, PUT, DELETE), eliminar con confirmación, estados de carga/error/sin conexión, observador de conectividad, reintento con WorkManager, migración BD 2→3, panel de pruebas del servidor y 15 pruebas nuevas. |

## Documentación

- `docs/ARQUITECTURA.md`: capas, flujo y decisiones.
- `docs/PERSISTENCIA.md`: tablas, migraciones, preferencias.
- `docs/API_REST.md`: TheMealDB y el servidor propio: endpoints, JSON y códigos HTTP.
- `docs/GEOLOCALIZACION.md`: pantalla Cerca, clave de Google Maps, permisos y privacidad.
- `docs/PRUEBAS.md`: pruebas y evidencias.
- `docs/SIGUIENTES_PASOS.md`: próximos pasos.
- `../NoLoBotes_Servidor/CONTRATO_API.md`: contrato completo del servidor.

El documento de requerimientos (Word), las capturas y las guías de exposición están fuera del código, en `../NOLOBOTES DOCUMENTACIÓN/`.

**Versiones fijadas:**
- Kotlin 2.1.20, AGP 8.9.2, Gradle 8.11.1
- Compose BOM 2025.04.01
- Room 2.7.1, DataStore 1.1.4, WorkManager 2.10.0
- Retrofit 2.11.0, OkHttp logging-interceptor 4.12.0, Coil 2.7.0
- maps-compose 6.6.0, play-services-maps 19.2.0, play-services-location 21.3.0
- `minSdk=26`, `targetSdk=35`
- Servidor: Node.js 24, Express 5.3, pg 8.23, PostgreSQL 16
