package com.nolobotes.domain.repository

import com.nolobotes.domain.model.*
import kotlinx.coroutines.flow.StateFlow

/** Sesión de la familia y perfil activo. El perfil activo queda como autor de lo que se registra o retira. */
interface AccountRepository {
    val state: StateFlow<AccountState>
    suspend fun signIn(email: String, password: String): AccountResult
    /** Firebase comprueba la contraseña y el servidor abre la sesión con su ID token. */
    suspend fun signInWithFirebase(email: String, password: String): AccountResult
    suspend fun register(familyName: String, email: String, password: String, firstProfile: String): AccountResult
    suspend fun addProfile(name: String): AccountResult
    suspend fun chooseProfile(id: String)
    /** Vuelve al selector sin cerrar la cuenta. */
    suspend fun switchProfile()
    /** Cierra la sesión y borra del teléfono el inventario de esta familia, incluido lo que no se haya subido. */
    suspend fun signOut()
}
