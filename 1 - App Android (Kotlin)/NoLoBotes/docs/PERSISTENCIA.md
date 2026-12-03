# Persistencia local

## Room sobre SQLite (BD versión 3)

Room es la capa de acceso y SQLite es el motor. El archivo es `nolobotes.db`.

| Tabla | Clave | Contenido |
| --- | --- | --- |
| `categorias` | `categoriaId` | Catálogo de 6 categorías, insertado al crear la base |
| `alimentos` | `idAlimento` (UUID) | Nombre, cantidad, unidad, ubicación, categoría, fechas (epochDay), activo, updatedAt, syncState (`LOCAL`, `PENDIENTE`, `SINCRONIZADO`) |
| `movimientos` | `idMovimiento` (UUID) | Retiros: alimento, nombre y cantidad retirada, unidad, destino, momento (epochMillis) y, desde la v3, syncState (`PENDIENTE`, `SINCRONIZADO`) |
| `recetas` | `idReceta` | Caché: título, imagen, categoría, área, instrucciones (null hasta abrir el detalle), fuente |
| `ingredientes_receta` | (`idReceta`, `posicion`) | Ingrediente y medida; se borran en cascada con la receta |
| `busquedas_receta` | (`termino`, `idReceta`) | Qué recetas devolvió cada búsqueda y cuándo; permite repetirla sin red |

**Reglas**
- `activo=false` saca el alimento del inventario sin borrarlo (trazabilidad).
- Desde la v2, un alimento puede tener **varios movimientos** (retiros parciales). La cantidad del alimento se descuenta en la misma transacción.
- El retiro valida 0 < cantidad ≤ disponible (RN-14). Si el resto llega a 0, el alimento se desactiva.
- Al repetir una búsqueda se actualizan título e imagen, pero no se borran las instrucciones ya guardadas (`@Upsert`, no `REPLACE`).

## Migración 1 → 2

`NoLoBotesDatabase.MIGRATION_1_2`, registrada en `AppContainer` con `.addMigrations(...)`:

1. Elimina el índice **único** `index_movimientos_idAlimento` y lo crea de nuevo **sin** unicidad.
2. Crea `recetas`, `ingredientes_receta` y `busquedas_receta`, con el mismo SQL que `app/schemas/.../2.json`.

No usa `fallbackToDestructiveMigration()`. `MigrationTest` (androidTest) crea una base v1 con un alimento y un movimiento, la migra y comprueba:
- que los datos siguen;
- que ahora se puede insertar un segundo movimiento;
- que las tablas nuevas existen.

## Migración 2 → 3 (app 0.3.0)

`NoLoBotesDatabase.MIGRATION_2_3` agrega `movimientos.syncState TEXT NOT NULL DEFAULT 'PENDIENTE'`. Los retiros que ya existían quedan pendientes de subir y se envían en la primera sincronización. `alimentos.syncState` existía desde la v1 con el valor `LOCAL` (nunca subido), así que no cambia. `MigrationTest` crea una base v2 con datos, la migra y comprueba que nada se pierde.

**Estados de sincronización**
- Alta: `LOCAL`. Edición o retiro de un alimento que el servidor ya tiene: `PENDIENTE` (lo hacen `OfflineInventoryRepository` y las consultas `markInactive` / `updateQuantity`).
- Solo pasa a `SINCRONIZADO` cuando el servidor confirma (201 o 200) y si el alimento no cambió mientras viajaba la solicitud (`updatedAt` igual al enviado).
- Eliminar borra la fila de `alimentos` solo si no tiene movimientos (la llave foránea RESTRICT también lo impediría).

## Base de datos del servidor (PostgreSQL)

El servidor `../NoLoBotes_Servidor` guarda el mismo modelo en PostgreSQL (`db/01_esquema.sql`): `categorias`, `alimentos` (UUID, `NUMERIC(12,3)`, `DATE`) y `movimientos`, con CHECK para RN-02 y RN-03, catálogos de unidad, ubicación y destino, `ON DELETE RESTRICT`, un disparador que actualiza `actualizado_en` y las vistas `v_alimentos_estado` (RN-04) y `v_impacto_mensual` (RN-15).

## Preferencias

| Tecnología | Archivo | Claves | Uso |
| --- | --- | --- | --- |
| Preferences DataStore | `settings.preferences_pb` | `dark_theme`, `inventory_sort`, `notifications_enabled`, `alert_48h`, `alert_24h`, `onboarding_completed` | Ajustes reactivos (Flow) |
| SharedPreferences | `nolobotes_ui_legacy.xml` | `welcome_tip_visible` | Consejo de bienvenida: ejemplo acotado del requisito del curso |
| Preferences DataStore | `session.preferences_pb` | `token`, `family_id`, `family_name`, `family_email`, `profiles`, `active_profile`, `last_family` | Sesión de la cuenta familiar (RF-23): el teléfono sigue conectado al abrir la app, también sin Internet |

- Ningún ajuste se guarda en los dos almacenes a la vez.
- Las preferencias nuevas van en DataStore.
- La contraseña no se guarda nunca: en `session.preferences_pb` vive solo el token de sesión, y al cerrar sesión se borra.

## Evidencias

Con la app en modo debug, abre App Inspection → **Database Inspector** → `nolobotes.db`:

1. Registra Leche, 2 L, y retira 0,5 L como "Usado en receta": `alimentos.cantidad = 1.5` y una fila en `movimientos`.
2. Retira el resto: `activo = 0` y una segunda fila.
3. Busca recetas con "pollo": filas en `recetas` y `busquedas_receta` con `termino = chicken`.
4. Abre una receta: `instrucciones` deja de ser null y aparecen filas en `ingredientes_receta`.
5. Activa el modo avión y repite "pollo": se ve el aviso "Sin conexión: mostrando la última búsqueda guardada".
6. Con el servidor apagado registra un alimento: queda `syncState = LOCAL`. Enciende el servidor y sincroniza: pasa a `SINCRONIZADO` y aparece en PostgreSQL (`SELECT nombre, activo FROM alimentos;`).
