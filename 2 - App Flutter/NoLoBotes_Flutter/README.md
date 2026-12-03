# NoLoBotes en Flutter (0.10.0)

Versión Flutter de NoLoBotes: inventario de alimentos del hogar para reducir el desperdicio (ODS 12).
Usa el mismo servidor propio de la app Kotlin (`../NoLoBotes_Servidor`, Node.js + Express + PostgreSQL).
Sigue la organización de widgets y navegación del proyecto Mi Market Flutter.

Avisa de los alimentos por vencer con notificaciones locales
(`flutter_local_notifications`), con la misma regla RN-16 que la app Kotlin.

Se entra de dos formas (RF-23): con la contraseña de la familia, que el servidor guarda
con scrypt, o con **Firebase Authentication**. Son la misma pantalla y el mismo formulario.

Desde 0.9.0 la app tiene cuatro pestañas en la barra de abajo, como la Kotlin:
**Inventario**, **Recetas**, **Impacto** y **Ajustes**.

Desde 0.10.0 el inventario se guarda en el teléfono (**offline-first**, como Room en la
app Kotlin). Se usa SQLite con el paquete `sqflite`:

- Cada alta, edición, retiro o eliminación se escribe primero en el teléfono y luego se
  sube al servidor. El id (UUID) lo genera el teléfono.
- Sin conexión, la app abre con la sesión guardada y muestra lo del teléfono. Una franja
  avisa «Sin conexión con el servidor» y cuántos cambios faltan subir.
- Cada alimento pendiente lleva un icono de nube. Los cambios se suben al pulsar
  «Reintentar», al deslizar para recargar y cada 30 segundos.
- Conflictos, igual que en Kotlin: un POST con 409 (ya estaba) pasa a PUT; un PUT con
  404 (el servidor lo perdió) pasa a POST.
- Impacto se calcula con los retiros guardados si el servidor no responde.
- La foto sigue necesitando conexión.
- Al cerrar sesión se intenta subir lo pendiente y se borra la copia del teléfono.

## Requisitos
- Flutter 3.47.9 (Dart 3.13). En esta PC está en `D:\DevCache\flutter` (fuera del PATH).
- Android SDK y un emulador con Android 8 o superior.
- El servidor NoLoBotes encendido para ingresar la primera vez: en `NoLoBotes_Servidor`,
  `npm run db:crear` (una vez) y `npm start`. Después la app funciona también sin él.

## Ejecutar
```powershell
$env:PUB_CACHE = "D:\DevCache\pub-cache"
$env:GRADLE_USER_HOME = "D:\DevCache\gradle"
D:\DevCache\flutter\bin\flutter pub get
D:\DevCache\flutter\bin\flutter run
```
El emulador ve la PC en `10.0.2.2:3000`. Para un teléfono por USB:
`adb reverse tcp:3000 tcp:3000` y `flutter run --dart-define=NOLOBOTES_API=http://localhost:3000/api`.

Cuenta de prueba, si la base tiene los ejemplos: `demo@nolobotes.test` / `Demo1234`, con los perfiles Ana, Luis y Sofía.

## Verificar
```powershell
D:\DevCache\flutter\bin\flutter analyze
D:\DevCache\flutter\bin\flutter test
D:\DevCache\flutter\bin\flutter build apk --debug
```
Las pruebas no necesitan el servidor: `test/servidor_simulado.dart` responde como el Express real.
`test/offline_test.dart` prueba la copia del teléfono, la sincronización y, con
`sqflite_common_ffi`, la base SQLite real en la PC.

## Organización
| Carpeta | Responsabilidad |
|---|---|
| `lib/main.dart` | Inicia Flutter y ejecuta `NoLoBotesApp` |
| `lib/app` | `MaterialApp`, tema Material 3, rutas con nombre (`RutasApp`) |
| `lib/widgets` | `CascaraPrincipal` (las cuatro pestañas), `InicioApp` (FutureBuilder), proveedores (InheritedWidget), estados de carga y error |
| `lib/screens` | Ingreso, perfiles, inventario, formulario, retiro, impacto, recetas, ajustes y estado del servidor |
| `lib/models` | `Alimento`, `Movimiento`, `Destino`, impacto, avisos (RN-16), recetas, ajustes y validaciones RN-02, RN-03, RN-14 |
| `lib/repositories` | Fachadas del inventario (offline-first: lista como `Stream` desde el teléfono y sincronización con el servidor) y de las recetas |
| `lib/servicios` | Copia local del inventario (`AlmacenLocalSqlite`, tablas alimentos, movimientos y meta), clientes REST con `http` (servidor propio y TheMealDB), mensajes de error del contrato, preferencias, notificaciones de aviso y fotos (RF-41) |
| `test` | Pruebas unitarias y de widgets |

## Rutas
| Ruta | Pantalla | Argumento |
|---|---|---|
| `/` | Inicio → Ingreso, «¿Quién eres?» o las cuatro pestañas, según la sesión | Ninguno |
| `/alimento` | Registrar o editar | `Alimento` o nada |
| `/retiro` | Usar / retirar | `Alimento` (obligatorio) |
| `/impacto` | Impacto | Ninguno |
| `/servidor` | Estado del servidor | Ninguno |
| `/avisos` | Avisos de vencimiento: interruptores de 48 h / 24 h y prueba | Ninguno |
| `/recetas` | Recetas por ingrediente | Nombre del ingrediente o nada |
| `/receta` | Una receta: ingredientes y preparación | `Receta` (obligatorio) |
| `/ajustes` | Cuenta, avisos, orden, tema y pruebas de conexión | Ninguno |

## Avisos de vencimiento (PB-06)

Misma regla **RN-16** que la app Kotlin: con 48 h avisa lo que vence hoy, mañana y en 2 días; con solo 24 h,
hoy y mañana; sin ningún aviso activo no notifica nada, ni siquiera lo ya vencido. El aviso sale a las 9:00.

La diferencia está en cómo se dispara. La Kotlin usa WorkManager y recalcula el aviso cada mañana. Flutter no
tiene un equivalente sin sumar otro plugin, así que `PlanificadorAvisos` adelanta el cálculo: simula cada uno de
los próximos 14 días y deja programada la notificación que tocaría ese día. Se vuelve a planificar cada vez que
cambia el inventario, así que el texto nunca queda viejo.

La regla vive en `lib/models/avisos.dart` y no depende de Android: se prueba con `flutter test`
(`test/avisos_test.dart`). `NotificadorNulo` permite que las pruebas de widgets corran sin tocar el sistema.

Sin el permiso de Android 13+ el interruptor queda apagado con su explicación, en vez de prometer un aviso que
no va a llegar. Sin permiso de alarma exacta se programa de forma inexacta en lugar de fallar.

## Foto de cada alimento (RF-41)

El formulario ofrece **Tomar foto**, **Galería** y **Quitar**. `image_picker` entrega la imagen ya
reducida a 1024 px con calidad 80: una foto de cámara pesa varios MB y para una miniatura sobra
con eso, así la subida es rápida con datos móviles y nunca se acerca al límite de 2 MB del servidor.

La foto se sube **después** de guardar el alimento, porque hasta ese momento el servidor no conoce
su id. Si la subida falla, el alimento ya quedó guardado: el repositorio añade el aviso al mensaje
en vez de hacer creer que no se registró nada.

| Clase (`lib/servicios/fotos.dart`) | Para qué |
|---|---|
| `SelectorDeFotos` | De dónde sale la imagen. `SelectorImagePicker` en el teléfono, `SelectorNulo` donde no hay cámara ni galería (las pruebas, un escritorio): ahí el formulario no ofrece la foto |
| `AlmacenFotos` | Dónde vive la imagen. Hoy `AlmacenFotosServidor` (PUT/GET/DELETE `…/alimentos/{id}/foto`) |

Firebase Storage exige el plan de pago **Blaze** para crear el bucket desde el 30/10/2024, y el
proyecto está en Spark, así que las fotos las guarda el servidor propio en PostgreSQL. Como las
pantallas solo conocen `AlmacenFotos`, pasar a Firebase Storage sería escribir otra implementación
de esa interfaz, sin tocar el formulario, el inventario ni el repositorio.

En el inventario, el alimento con foto muestra la miniatura en lugar del icono de su categoría;
mientras baja, o si falla, se ve el icono de siempre. La dirección lleva
`?v=<fotoActualizadaEn>` para que al reemplazar la foto no se siga viendo la anterior desde la caché.

## Entrar con Firebase Authentication (RF-23)

La pantalla de ingreso tiene dos botones sobre el mismo formulario:

| Botón | Quién comprueba la contraseña | Qué viaja al servidor |
|---|---|---|
| «Iniciar sesión» | El servidor NoLoBotes, con scrypt | El correo y la contraseña |
| «Entrar con Firebase» | Firebase Authentication | Solo el **ID token** |

Con Firebase la contraseña no llega al servidor NoLoBotes. El servidor verifica el ID
token (firma RS256 contra las claves públicas de Google, más `aud`, `iss` y `exp`) y
devuelve el **mismo** token de sesión que el ingreso normal: de ahí en adelante la app
no distingue cómo entró la familia.

### Ya está configurado

Proyecto **`nolobotes-4026a`**, app Android `com.nolobotes.flutter`. Los cuatro valores
de `google-services.json` están en `lib/firebase/opciones_firebase.dart`, y el servidor
tiene el mismo `projectId` en `FIREBASE_PROJECT_ID` (archivo `.env`).

El `apiKey` de Firebase **no es un secreto**: viaja dentro de cada APK e identifica al
proyecto, no autoriza nada. Lo que protege la cuenta es que el servidor verifique el ID
token y que Authentication solo acepte los proveedores habilitados.

No hace falta `google-services.json` dentro del proyecto: las opciones se pasan a
`Firebase.initializeApp(options:)` desde el código. Tampoco una cuenta de servicio en el
servidor, que solo usa las claves públicas de Google.

**Authentication → Correo electrónico/contraseña** ya está habilitado en la consola, y el
ingreso por Firebase se comprobó contra el proyecto real. Si alguien usa otro proyecto sin
habilitarlo, Firebase responde `CONFIGURATION_NOT_FOUND` y el ingreso propio del servidor funciona igual.

### Usar otro proyecto

Sin tocar el código, con `--dart-define` (y el mismo `projectId` en el `.env` del servidor):

```powershell
D:\DevCache\flutter\bin\flutter run `
  --dart-define=FIREBASE_API_KEY=AIza... `
  --dart-define=FIREBASE_APP_ID=1:123456789012:android:abc123 `
  --dart-define=FIREBASE_PROJECT_ID=otro-proyecto `
  --dart-define=FIREBASE_SENDER_ID=123456789012
```

Si se deja vacío cualquiera de los cuatro, el botón de Firebase no aparece y la app
funciona con el ingreso propio. Por eso `flutter test` y `flutter build` nunca dependen
de la consola de Firebase.

## Recetas (PB-05)
«¿Qué cocino con esto?» busca recetas por ingrediente en
[TheMealDB](https://www.themealdb.com/api.php), un servicio público de solo lectura.
Son dos consultas GET: `filter.php?i=` para la lista y `lookup.php?i=` para una receta.

- El inventario **no** se envía: solo viaja el ingrediente buscado.
- Los atajos proponen lo que vence antes, para consumirlo primero (PB-05).
- `traductor_ingredientes.dart` pasa el nombre del inventario al término que pide la API
  («Pechuga de pollo» → `chicken_breast`), con tildes y plurales. Es la misma tabla de la
  app Kotlin, comprobada contra el servicio.
- Lo consultado queda guardado en el teléfono: sin Internet se muestra la última búsqueda,
  con la fecha a la vista, y las recetas ya abiertas siguen disponibles.

## Ajustes
Reúne lo que antes estaba repartido: la cuenta de la familia (cambiar de perfil, cerrar
sesión), los avisos de vencimiento, el orden del inventario, el tema oscuro, las dos
pruebas de conexión (TheMealDB y el servidor propio) y la versión.

El tema y el orden se guardan con `shared_preferences`, con las mismas claves
(`dark_theme`, `inventory_sort`) que el DataStore de la app Kotlin.

## Diferencias con la app Kotlin 0.6.0
- La app Kotlin también entra con Firebase, pero la cuenta se crea en la consola o en esta app.
- No guarda datos en el teléfono: sin servidor muestra el error y el botón Reintentar.
- La foto del alimento (RF-41) solo está en Flutter: la Kotlin no la tiene.
- De la Kotlin falta aquí **Cerca** (puntos de donación en el mapa) y, de Ajustes, la
  introducción y el consejo de bienvenida.
