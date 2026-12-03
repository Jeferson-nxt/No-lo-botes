import 'package:firebase_core/firebase_core.dart';

/// Datos del proyecto de Firebase **nolobotes-4026a**, app Android
/// `com.nolobotes.flutter`. Salen de `google-services.json`, que da la consola de
/// Firebase al registrar la app (Configuración del proyecto → Tus apps).
///
/// **El `apiKey` de Firebase no es un secreto.** Viaja dentro de cada APK y en cada
/// solicitud desde el teléfono: identifica al proyecto, no autoriza nada. Lo que
/// protege la cuenta es que el servidor NoLoBotes verifique el ID token y que
/// Authentication solo acepte los proveedores habilitados. Por eso estos valores
/// pueden estar en el código, que es lo que hace también `flutterfire configure`.
///
/// Se pueden cambiar sin tocar el código, para usar otro proyecto:
/// ```
/// flutter run --dart-define=FIREBASE_PROJECT_ID=otro-proyecto ...
/// ```
///
/// Si se vacía cualquiera de los cuatro, la app abre igual con el ingreso propio del
/// servidor y el botón de Firebase no aparece.
///
/// El `projectId` debe ser **el mismo** que `FIREBASE_PROJECT_ID` en el `.env` del
/// servidor: es contra ese id que se comprueba el `aud` del token.
class OpcionesFirebase {
  const OpcionesFirebase._();

  static const apiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: 'AIzaSyCt-EimoTVtiaWgL4dN496WFPnhJebjyns',
  );
  static const appId = String.fromEnvironment(
    'FIREBASE_APP_ID',
    defaultValue: '1:786617104856:android:26a6c9bf47995418a41aad',
  );
  static const projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'nolobotes-4026a',
  );
  static const senderId = String.fromEnvironment(
    'FIREBASE_SENDER_ID',
    defaultValue: '786617104856',
  );

  /// Los cuatro datos son obligatorios: con uno a medias, `initializeApp` falla.
  static bool get estaConfigurado =>
      apiKey.isNotEmpty &&
      appId.isNotEmpty &&
      projectId.isNotEmpty &&
      senderId.isNotEmpty;

  /// Qué falta, para poder decirlo en pantalla en vez de fallar sin explicación.
  static List<String> get faltantes => [
    if (apiKey.isEmpty) 'FIREBASE_API_KEY',
    if (appId.isEmpty) 'FIREBASE_APP_ID',
    if (projectId.isEmpty) 'FIREBASE_PROJECT_ID',
    if (senderId.isEmpty) 'FIREBASE_SENDER_ID',
  ];

  static FirebaseOptions get opciones => FirebaseOptions(
    apiKey: apiKey,
    appId: appId,
    projectId: projectId,
    messagingSenderId: senderId,
  );
}
