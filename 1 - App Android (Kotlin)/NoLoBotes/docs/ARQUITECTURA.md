# Arquitectura y alcance

## Relación con los informes

La versión 0.1.0 siguió el informe de la Semana 7 (persistencia local). La 0.2.0 completa lo que el título del proyecto promete ("recomendaciones de consumo"). También añade lo que el informe dejó para después: caché de recetas (RecetaCache / IngredienteReceta), preferencias de avisos y bandera de onboarding.

| Historia | Incremento |
| --- | --- |
| PB-02 Registrar alimento | Alta validada en Room, con DatePicker y atajos de vencimiento |
| PB-03 Consultar inventario | Consulta reactiva, búsqueda y filtros (por vencer, ubicación), resumen |
| PB-04 Editar / retirar | Edición y retiro **total o parcial** con destino e historial |
| PB-05 Prioridad | Orden por vencimiento, colores con texto, sugerencias de recetas por urgencia |
| PB-06 / PB-15 Preferencias | DataStore: avisos 48/24 h, orden, tema, onboarding |
| PB-07 Offline | Inventario, historial, impacto y recetas ya vistas, sin red |
| PB-14 Accesibilidad | Filas completas seleccionables, descripciones para TalkBack, estado en texto y color |

## Capas

| Paquete | Responsabilidad | Evitar |
| --- | --- | --- |
| `ui/screens`, `ui/components` | Dibujar el UiState y emitir eventos. Pedir permisos del sistema. | SQL, Retrofit, reglas de negocio |
| `ui/navigation` | Rutas, barra inferior y creación de ViewModels | Lógica de negocio |
| `viewmodel` | Estado (`StateFlow<XxxUiState>`), coordinar corrutinas, validar entradas | Context de Activity, DAO, Retrofit |
| `domain/model` | Modelos y reglas puras: vencimiento, avisos, impacto | Dependencias Android |
| `domain/validation` | `FoodValidator` (RN-02/03), `ConsumptionRule` (RN-14) | Composables |
| `domain/repository` | Contratos: Inventory, Settings, Recipe, AlertScheduler, Sync, ConnectivityObserver, SyncScheduler | Implementaciones |
| `data/local` | Room (entidades, DAO, migraciones), caché de recetas, DataStore, SharedPreferences | UI |
| `data/remote` | `RetrofitClient` (configuración central), TheMealDB, traductor de ingredientes | Estado de pantalla |
| `data/remote/server` | Interfaz Retrofit del servidor propio, DTO, `apiCall`/`ApiResult`, mapeo Room ↔ JSON | Room directo, pantallas |
| `data/repository` | Implementar contratos, transacciones, mapeo, códigos HTTP, sincronización | Navegación |
| `data/network` | `ConnectivityObserver` con `ConnectivityManager` | Decidir qué sincronizar |
| `data/location` | Ubicación con Play Services y respaldo al `LocationManager` | Decidir si se puede pedir (lo decide el ViewModel con `NearbyRules`) |
| `data/alerts`, `data/sync` | WorkManager: avisos y reintento de la sincronización | Decidir qué avisar (lo decide `ExpirationAlertPolicy`) |
| `AppContainer` | Instancias únicas, alcance de corrutinas de la app e inyección manual | Estado visual |

## Servidor propio (0.3.0)

```
Compose ──eventos──> ViewModel (StateFlow) ──> SyncRepository ──> Room (primero, sin red)
   ^                                              │
   └──── UiState (ServerUiState) <────────────────┴──> Retrofit ──HTTP JSON──> Express ──SQL──> PostgreSQL
```

- El teléfono guarda primero en Room; la sincronización sube después (offline-first, RN-13).
- `ServerSyncRepository` usa un `Mutex` (una sincronización a la vez) y un `CoroutineScope` de aplicación: salir de una pantalla no corta una subida.
- `ServerUiState` traduce `SyncStatus` a los estados de la tarjeta: cargando, éxito, error, sin conexión y vacío.
- Detalle de endpoints, errores y algoritmo: `API_REST.md` y `../NoLoBotes_Servidor/CONTRATO_API.md`.

## Pantallas y su ViewModel

| Pantalla | ViewModel | UiState |
| --- | --- | --- |
| Onboarding | SettingsViewModel | `SettingsUiState.settings.onboardingCompleted` |
| Inventario | InventoryViewModel | `InventoryUiState`: lista, resumen, filtros, diálogos de retiro y de eliminar, estado del servidor (`ServerUiState`), mensaje |
| Formulario | FoodFormViewModel | `FoodFormUiState`: borrador en SavedStateHandle |
| Recetas | RecipesViewModel | `RecipesUiState`: sugerencias, resultados, origen (red/caché) |
| Detalle receta | RecipeDetailViewModel | `RecipeDetailUiState` |
| Impacto | ImpactViewModel | `ImpactUiState`: resumen del mes, total, historial |
| Ajustes | SettingsViewModel | `SettingsUiState`: preferencias, prueba de TheMealDB y del servidor propio (`checkingServer`, `serverCheck`), mensaje |

## Flujos clave

**Retiro parcial**
1. "Usar / retirar" abre el diálogo con la cantidad completa prellenada.
2. El ViewModel valida con `ConsumptionRule` (mayor que 0 y no más de lo disponible).
3. El repositorio, en una transacción, descuenta la cantidad (o desactiva el alimento si llega a 0) e inserta el movimiento.
4. Room emite el inventario nuevo y aparece un mensaje.

**Recetas offline-first**
1. El ingrediente se normaliza y se traduce, por ejemplo "Limones" → `lime`.
2. `GET filter.php?i=lime`.
3. Si responde 200, se guarda la búsqueda en Room y se muestra.
4. Sin red o con error HTTP, se usa la última búsqueda guardada y se indica en la pantalla.
5. El detalle se lee primero de Room; si no está, se hace `GET lookup.php` y se guarda.

**Registrar con respaldo en el servidor**
1. `FoodFormViewModel` valida y guarda en Room con `syncState = LOCAL`. La pantalla vuelve al inventario.
2. Pide `requestSync()`. El repositorio hace `GET alimentos` y luego `POST alimentos` con el UUID del teléfono.
3. Con 201 marca el alimento `SINCRONIZADO`; la tarjeta muestra "En el servidor" y sale el mensaje "(POST 201)".
4. Sin servidor queda "Por subir"; WorkManager reintenta y, al volver la red, `ConnectivityObserver` dispara otra sincronización.

**Eliminar**
1. El ícono de papelera abre la confirmación. Cancelar no envía nada.
2. Con retiros, no se envía el DELETE (RN-20). Si nunca se subió, solo se borra del teléfono.
3. Si no, `DELETE alimentos/{id}`; con 200 o 404 se borra de Room. Sin conexión o con 5xx no se borra y el diálogo muestra el motivo.

**Aviso diario**
1. SettingsViewModel mantiene un trabajo periódico de WorkManager según `notifications_enabled`.
2. El worker lee Room y DataStore.
3. `ExpirationAlertPolicy` decide qué avisar.
4. `AlertNotifier` muestra la notificación, si hay permiso.

## Decisiones

- Un solo módulo `app`, con capas por paquetes. Para este tamaño no hacen falta varios módulos ni Hilt.
- Las reglas que deciden (avisos, impacto, retiro) son funciones puras en `domain`, probadas en JVM.
- Las pantallas reciben estado y callbacks agrupados (`InventoryActions`, `SettingsActions`).
- Las recetas vienen en inglés porque TheMealDB no ofrece español. Se traduce solo el término de búsqueda.
- La paleta Material 3 propia usa verde (aprovechar), ámbar (pronto) y rojo (vencido / desperdicio). No usa color dinámico, para mantener la identidad.
- El servidor no reemplaza a Room: el inventario debe funcionar sin Internet. Por eso se sincroniza en vez de consultar el servidor en cada pantalla.
- El id lo genera el teléfono (UUID) para poder registrar sin conexión; el servidor lo acepta y responde 409 si ya existe.
- PUT envía el estado completo (no PATCH): una edición y el efecto de un retiro se suben igual, y repetir la solicitud no cambia el resultado.
- Un solo `RetrofitClient` para TheMealDB y el servidor propio: misma configuración y conexiones compartidas.
