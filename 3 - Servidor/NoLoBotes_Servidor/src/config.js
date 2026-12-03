// Configuración por variables de entorno. Si existe un archivo .env, se lee primero (ver .env.example).
try {
  process.loadEnvFile();
} catch {
  // Sin .env: se usan los valores por defecto de abajo.
}

module.exports = {
  puerto: Number(process.env.PORT) || 3000,
  // Solo la propia PC: el emulador llega por 10.0.2.2 y un teléfono USB por "adb reverse".
  host: process.env.HOST || "127.0.0.1",
  baseDeDatos: {
    host: process.env.PGHOST || "localhost",
    port: Number(process.env.PGPORT) || 5432,
    user: process.env.PGUSER || "postgres",
    password: process.env.PGPASSWORD || undefined,
    database: process.env.PGDATABASE || "nolobotes"
  },
  // ?demora=ms en GET /api/alimentos sirve para demostrar el tiempo de espera de la app.
  demoraMaxima: 30000,
  // Una sesión sin usar durante este tiempo se vence; cada uso renueva el plazo.
  diasDeSesion: 90,
  // Firebase Authentication (RF-23). Sin FIREBASE_PROJECT_ID el servidor sigue
  // funcionando con su propio ingreso y POST /api/auth/firebase responde 503:
  // es preferible rechazar que aceptar un token que no se puede comprobar.
  firebase: {
    projectId: process.env.FIREBASE_PROJECT_ID || null
  }
};
