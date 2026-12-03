# Continuación sugerida

Hecho en 0.2.0: recetas con API y caché, retiro parcial, avisos, introducción, impacto, DatePicker y filtros. Hecho en 0.3.0: servidor propio (Express + PostgreSQL) y respaldo del inventario con Retrofit, CRUD, estados de conexión y reintento con WorkManager. Hecho en 0.4.0: pantalla Cerca con Google Maps, puntos de donación, permisos de ubicación y aviso de privacidad. Lo que sigue, por prioridad:

1. **Cerrar el sprint de geolocalización.**
   - Crear la clave de Google Maps, ponerla en `local.properties` y repetir TC-40 para ver el mapa renderizado.
   - Llamar a los 12 puntos del catálogo, confirmar dirección, horario y qué reciben, y marcarlos `verified = true`.
   - Mientras no estén confirmados, la pantalla los muestra con "(por confirmar)": no quitar ese aviso antes de tiempo.
2. **Validar en el teléfono del equipo.**
   - Correr `connectedDebugAndroidTest`.
   - Hacer el recorrido TC-01..TC-18 de `PRUEBAS.md`.
   - Tomar evidencia real: Database Inspector, notificación, modo avión.
3. **Lista de compras.**
   - Al retirar un alimento, ofrecer "añadir a la lista de compras".
   - Antes de comprar, mostrar lo que ya hay en casa. Evitar comprar de más es la otra mitad del ODS 12.3.
   - Requiere tabla Room nueva y migración 2→3.
4. **Errores por campo en el formulario.**
   - Hoy el error se muestra en una tarjeta general.
   - `FoodValidator` podría devolver el campo con error para marcarlo (`isError`).
5. **Vida útil sugerida por categoría.**
   - Al elegir "Lácteos" + "Refrigerador", proponer una fecha de vencimiento típica.
   - Tabla local de referencia, sin red.
6. **Cuenta y servidor en Internet.**
   - La sincronización ya existe (0.3.0), pero el servidor no tiene usuarios: hoy guarda un solo inventario y escucha solo en la PC.
   - Falta Firebase Authentication (o login propio con token), una columna de dueño u hogar en PostgreSQL y HTTPS para publicarlo.
   - Con varios dispositivos, decidir conflictos con `actualizadoEn` en vez de "gana el teléfono".
7. **Hogar compartido.** Varios miembros con el mismo inventario. Depende del punto 6.
8. **Escaneo.** Código de barras (ML Kit) para autocompletar el nombre, o lectura de la fecha. Es opcional; no reemplaza el registro manual.
9. **Calidad.**
   - Probar con TalkBack, texto al 200 % y rotación.
   - Activar R8 en release con reglas para los DTO de Gson.
   - Mover los textos a `strings.xml` para traducir.

## Regla para cualquier función nueva

1. Definir el comportamiento y los datos.
2. Cambiar en este orden: modelo/contrato (`domain`) → implementación (`data`) → ViewModel/UiState → pantalla y navegación.
3. Si cambias una entidad Room: subir la versión, escribir `Migration(n, n+1)` y probarla con `MigrationTest`.
4. No poner consultas Room ni llamadas Retrofit dentro de un Composable.

## Referencias

- Arquitectura: https://developer.android.com/topic/architecture/recommendations
- Room y migraciones: https://developer.android.com/training/data-storage/room/migrating-db-versions
- DataStore: https://developer.android.com/topic/libraries/architecture/datastore
- WorkManager: https://developer.android.com/topic/libraries/architecture/workmanager
- Permiso de notificaciones (Android 13+): https://developer.android.com/develop/ui/views/notifications/notification-permission
- TheMealDB: https://www.themealdb.com/api.php
- Retrofit: https://square.github.io/retrofit/
- Maps Compose: https://github.com/googlemaps/android-maps-compose
- Permisos de ubicación: https://developer.android.com/develop/sensors-and-location/location/permissions
