package com.nolobotes.data.firebase

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseNetworkException
import com.google.firebase.FirebaseOptions
import com.google.firebase.FirebaseTooManyRequestsException
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.auth.FirebaseAuthException
import com.nolobotes.BuildConfig
import com.nolobotes.domain.repository.FirebaseSignIn
import com.nolobotes.domain.repository.FirebaseTokenResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.tasks.await

/**
 * Firebase Authentication con correo y contraseña. La contraseña solo va a Firebase: al servidor NoLoBotes le llega
 * el ID token. Los datos del proyecto salen de BuildConfig, así que no hace falta google-services.json.
 */
class FirebaseAuthSignIn(context: Context) : FirebaseSignIn {
    private val auth: FirebaseAuth by lazy {
        val firebaseApp = FirebaseApp.getApps(context).firstOrNull { it.name == FirebaseApp.DEFAULT_APP_NAME }
            ?: FirebaseApp.initializeApp(context, FirebaseOptions.Builder()
                .setApiKey(BuildConfig.FIREBASE_API_KEY)
                .setApplicationId(BuildConfig.FIREBASE_APP_ID)
                .setProjectId(BuildConfig.FIREBASE_PROJECT_ID)
                .setGcmSenderId(BuildConfig.FIREBASE_SENDER_ID)
                .build())
        FirebaseAuth.getInstance(firebaseApp)
    }

    override suspend fun idToken(email: String, password: String): FirebaseTokenResult = try {
        val user = auth.signInWithEmailAndPassword(email, password).await().user
        val token = user?.getIdToken(false)?.await()?.token
        if (token.isNullOrEmpty()) FirebaseTokenResult.Failure("Firebase no devolvió la credencial de la sesión.")
        else FirebaseTokenResult.Token(token)
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        FirebaseTokenResult.Failure(message(e))
    }

    override fun signOut() = auth.signOut()

    private fun message(e: Exception) = when (e) {
        is FirebaseNetworkException -> "No se pudo conectar con Firebase. Revisa tu conexión."
        is FirebaseTooManyRequestsException -> "Demasiados intentos. Espera un momento antes de volver a probar."
        is FirebaseAuthException -> when (e.errorCode) {
            "ERROR_INVALID_CREDENTIAL", "ERROR_INVALID_EMAIL", "ERROR_WRONG_PASSWORD", "ERROR_USER_NOT_FOUND" ->
                "Correo o contraseña incorrectos en Firebase."
            "ERROR_USER_DISABLED" -> "Esa cuenta de Firebase está deshabilitada."
            "ERROR_OPERATION_NOT_ALLOWED" -> "El proyecto de Firebase no tiene habilitado el ingreso con correo y contraseña."
            else -> "No se pudo entrar con Firebase (${e.errorCode})."
        }
        else -> "No se pudo entrar con Firebase: ${e.message ?: e.javaClass.simpleName}"
    }
}
