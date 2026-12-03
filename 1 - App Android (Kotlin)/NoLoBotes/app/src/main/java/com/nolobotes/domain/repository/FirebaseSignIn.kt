package com.nolobotes.domain.repository

/** Lo que la app necesita de Firebase Authentication. Es un contrato para probar el ingreso sin red ni proyecto real. */
interface FirebaseSignIn {
    /** Comprueba el correo y la contraseña en Firebase y devuelve el ID token que verificará el servidor. */
    suspend fun idToken(email: String, password: String): FirebaseTokenResult
    fun signOut()
}

sealed interface FirebaseTokenResult {
    data class Token(val value: String) : FirebaseTokenResult
    data class Failure(val message: String) : FirebaseTokenResult
}
