# NoLoBotes · Entrega final (EF)

Desarrollo de Aplicaciones Móviles (21480) · UPN Trujillo · 2026-2

## Qué hay en esta carpeta

| Carpeta / archivo | Contenido |
|---|---|
| `NoLoBotes_Informe_Final_UPN.docx` / `.pdf` | Informe final según la plantilla del curso (versión del equipo, 02/12/2026). Siete objetivos específicos, todos cumplidos. |
| `1 - App Android (Kotlin)/NoLoBotes` | App nativa 0.6.0 (Jetpack Compose, Room, DataStore, WorkManager, Retrofit). |
| `2 - App Flutter/NoLoBotes_Flutter` | App Flutter 0.10.0 (Material 3, http, SQLite con sqflite para usar el inventario sin conexión, Firebase Authentication, foto del alimento). |
| `3 - Servidor/NoLoBotes_Servidor` | API REST 1.1.0 (Node.js + Express 5 + PostgreSQL), 20 endpoints. |
| `4 - Base de datos` | Scripts SQL (esquema, categorías, ejemplos) y respaldo completo del 01/12/2026. |
| `5 - APK` | `NoLoBotes-Android-Kotlin-0.6.0-debug.apk` y `NoLoBotes-Flutter-0.10.0-release.apk`. |
| `6 - Capturas` | 58 capturas de las dos apps, por versión. Incluye la prueba sin conexión de Flutter 0.10.0. |
| `7 - Documentación` | Requerimientos, informe T3, guía técnica, presentación T3, presentación final (8 diapositivas, `.pptx` y `.pdf`) e informe de la semana 7. |
| `Rúbrica de Evaluación.pdf` | Rúbrica de la EF. |

## Cómo levantar todo

### 1. Base de datos y servidor
Requisitos: Node.js 20 o superior y PostgreSQL 16.

```powershell
cd "3 - Servidor\NoLoBotes_Servidor"
copy .env.example .env      # y poner la contraseña de PostgreSQL en PGPASSWORD
npm install
npm run db:reiniciar        # crea la base con datos de ejemplo y fechas del día
npm start                   # escucha en http://127.0.0.1:3000
```

Otra opción: restaurar el respaldo en una base vacía:
`psql -U postgres -d nolobotes -f "4 - Base de datos\respaldo_nolobotes_2026-12-01.sql"`.

Cuenta de prueba (datos ficticios): `demo@nolobotes.test` / `Demo1234`, con los perfiles Ana, Luis y Sofía.

### 2. App Android (Kotlin)
Android Studio → Open → `1 - App Android (Kotlin)\NoLoBotes` → Run en un emulador.
El emulador ve el servidor en `10.0.2.2:3000`. Para la pantalla Cerca con mapa, agregar
`MAPS_API_KEY=...` en `local.properties` (sin clave, muestra la lista sin mapa).

### 3. App Flutter
```powershell
cd "2 - App Flutter\NoLoBotes_Flutter"
flutter pub get
flutter run
```
En un teléfono por USB: `adb reverse tcp:3000 tcp:3000` y
`flutter run --dart-define=NOLOBOTES_API=http://localhost:3000/api`.

O instalar directamente los APK de `5 - APK`. El APK de Flutter busca el servidor en
`localhost:3000`: antes de abrirlo, correr `adb reverse tcp:3000 tcp:3000`.

La app Flutter necesita el servidor solo para ingresar la primera vez. Después abre y
funciona sin conexión con lo guardado en el teléfono, y sube los cambios cuando vuelve.

## Pruebas (verificadas el 01/12/2026)

| Módulo | Comando | Resultado |
|---|---|---|
| App Kotlin | `gradlew testDebugUnitTest` | 63 / 63 |
| App Flutter | `flutter test` | 116 / 116 |
| App Flutter | `flutter analyze` | Sin advertencias |
| Servidor | `npm test` (con PostgreSQL encendido) | 74 / 74 |

## Qué no se incluye
- `.env` del servidor (tiene la contraseña local de PostgreSQL): se entrega `.env.example`.
- `local.properties`, `build/`, `node_modules/` y cachés: se regeneran al abrir o compilar.
