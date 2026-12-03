# Geolocalización y Google Maps (pantalla Cerca, 0.4.0)

Sprint del 31/10/2026: **antes de botar un alimento, ver dónde donarlo**. La pantalla Cerca muestra en un mapa y
en una lista los puntos que reciben alimentos, ordenados por distancia. Es la otra cara del destino
"Regalado / donado" que ya existía en el retiro (RF-08) y en Impacto (RF-17).

Requerimientos que cubre: **RF-36** (mapa y lista), **RF-37** (ubicación con permiso), **RF-38** (filtros, búsqueda
y "Cómo llegar") y **RF-39** (interruptor en Ajustes). Reglas: **RN-21**, **RN-22** y **RN-23**.

## Clave de Google Maps

La clave **no está en el repositorio**. Se lee de `local.properties` o de la variable de entorno `MAPS_API_KEY`:

```properties
# NoLoBotes/local.properties  (este archivo no se versiona)
MAPS_API_KEY=AIza...
```

`app/build.gradle.kts` la pasa al manifiesto como marcador (`${MAPS_API_KEY}`) y publica la bandera
`BuildConfig.MAPS_KEY_SET`. **Sin clave la app compila y funciona igual**: en lugar del mapa aparece un recuadro
que explica cómo ponerla, y la lista, las distancias, los filtros y "Cómo llegar" siguen trabajando. Es a propósito:
un mapa gris con un error de autenticación en la consola sería peor que un mensaje claro.

Para crear la clave: consola de Google Cloud → habilitar **Maps SDK for Android** → *Credenciales* → crear clave de
API → restringirla a aplicaciones Android con el paquete `com.nolobotes` y la huella SHA-1 del certificado
(`keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android`).

## Permisos

| Permiso | Para qué | Cuándo se pide |
| --- | --- | --- |
| `ACCESS_COARSE_LOCATION` | Ordenar los puntos por cercanía | Solo después de que el usuario acepta el aviso de privacidad de la pantalla |
| `ACCESS_FINE_LOCATION` | Se declara para el punto azul del mapa; **la app funciona con el aproximado** | Igual que el anterior (Android los presenta juntos) |

`uses-feature android.hardware.location` va con `required="false"`: un teléfono sin GPS instala la app igual, porque
la lista de puntos no depende de la ubicación.

**El orden importa.** Primero el aviso propio (qué se usa, dónde se queda, cómo se apaga), después el diálogo de
Android. Esa es la regla RN-22 y está probada: `NearbyViewModelTest` falla si alguien llama al proveedor de
ubicación sin consentimiento guardado.

Negar el permiso no rompe nada: la pantalla muestra una tarjeta con el botón "Conceder permiso" y la lista completa
sin distancias, con el filtro de radio desactivado (RN-21).

## Privacidad

Lo que se guarda de la ubicación: **nada**. En DataStore solo vive `location_consent`, un sí o un no.

- La posición se queda en `NearbyUiState.origin`, en memoria del ViewModel. Al cerrar la app desaparece.
- No entra a Room, no entra a DataStore y no se envía al servidor NoLoBotes ni a TheMealDB (RNF-16).
- Se pide con `PRIORITY_BALANCED_POWER_ACCURACY`: para saber qué mercado queda más cerca no hace falta saber en
  qué vereda está la persona, y gasta menos batería.
- Apagar el interruptor de Ajustes descarta la ubicación en el acto, sin esperar a que se cierre la app.
- "Cómo llegar" entrega a Google Maps **solo el destino** (`geo:lat,lon?q=lat,lon(nombre)`), nunca dónde está el usuario.

## Cómo está armado

| Archivo | Qué hace |
| --- | --- |
| `domain/model/Nearby.kt` | `GeoPoint`, `DonationPoint`, `SearchRadius`, `LocationResult`, distancias Haversine (`Geo`) y los filtros y el orden (`NearbyRules`). Sin dependencias de Android: se prueba en la JVM. |
| `domain/repository/Repositories.kt` | Contratos `DonationPointRepository` y `LocationProvider`. |
| `data/local/DonationCatalog.kt` | Los 12 puntos de Trujillo que viajan dentro de la app. |
| `data/repository/CatalogDonationPointRepository.kt` | Implementa el contrato leyendo el catálogo. Mañana podría leerlo del servidor sin tocar la pantalla. |
| `data/location/PlayServicesLocationProvider.kt` | Proveedor fusionado de Google Play Services, con respaldo al `LocationManager` de Android. |
| `viewmodel/NearbyViewModel.kt` | Decide cuándo pedir la ubicación, traduce cada resultado a un mensaje y recalcula la lista. |
| `ui/screens/NearbyScreen.kt` | `GoogleMap` de maps-compose, tarjetas de aviso y permiso, filtros, lista e intent de Maps. |

### Por qué hay un respaldo al `LocationManager`

En el emulador (y en cualquier teléfono sin servicios de Google) `getCurrentLocation` y `lastLocation` devuelven
`null`. Cuando eso pasa, el proveedor pide la última posición conocida al `LocationManager` del sistema, que no
depende de Google. Sin ese respaldo la pantalla sería inútil en esos equipos.

## El catálogo todavía no está confirmado

Los 12 puntos son **datos de referencia**: coordenadas de lugares públicos conocidos de Trujillo y horarios
aproximados. Todos llevan `verified = false` y la pantalla los muestra con "(por confirmar)" y un aviso al pie.

Antes de publicar la app hay que llamar a cada institución, confirmar dirección, horario y qué reciben, y recién
ahí poner `verified = true`. `GeolocationRulesTest` falla si alguien marca uno como verificado sin esa conversación.

## Qué se probó

- **JVM** (`GeolocationRulesTest`, `NearbyViewModelTest`): distancias contra valores conocidos, radio, orden,
  filtros, búsqueda, el consentimiento, cada resultado de ubicación y la revisión del catálogo.
- **Dispositivo** (`LocationProviderTest`): una posición simulada llega al dominio como `GeoPoint`.
  Necesita `appops set com.nolobotes android:mock_location allow` (la prueba lo concede sola) y que la app esté en
  primer plano, porque desde Android 10 una app en segundo plano no recibe ubicación.
- **A mano** en el emulador: TC-31 a TC-38 de `PRUEBAS.md`, con capturas en
  `../../NOLOBOTES DOCUMENTACIÓN/Capturas app 0.4.0/`.

Lo que **no** se probó: el mapa renderizado, porque todavía no hay clave.

## Referencias

- Maps Compose: https://github.com/googlemaps/android-maps-compose
- Maps SDK for Android: https://developers.google.com/maps/documentation/android-sdk/start
- Ubicación en Android: https://developer.android.com/develop/sensors-and-location/location
- Permisos de ubicación: https://developer.android.com/develop/sensors-and-location/location/permissions
- Intents de Google Maps: https://developers.google.com/maps/documentation/urls/android-intents
