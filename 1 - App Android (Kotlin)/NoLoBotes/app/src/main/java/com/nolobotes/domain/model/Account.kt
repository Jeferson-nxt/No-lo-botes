package com.nolobotes.domain.model

/** Cuenta familiar (RF-23): un correo y una contraseña por familia y un perfil por integrante. */
data class Profile(val id: String, val name: String) {
    val initial get() = name.take(1).uppercase().ifEmpty { "?" }
}
data class FamilyAccount(val id: String, val name: String, val email: String)
data class AccountSession(val token: String, val family: FamilyAccount, val profiles: List<Profile>,
    val activeProfileId: String? = null) {
    /** Null si el perfil guardado ya no existe: la app vuelve a preguntar quién es. */
    val activeProfile get() = profiles.firstOrNull { it.id == activeProfileId }
}

/** Qué debe ver el usuario: ingreso, selector de perfil o la app. */
sealed interface AccountState {
    data object Loading : AccountState
    data object SignedOut : AccountState
    data class ChooseProfile(val session: AccountSession) : AccountState
    data class Ready(val session: AccountSession, val profile: Profile) : AccountState
}

sealed interface AccountResult {
    data object Success : AccountResult
    data class Failure(val message: String) : AccountResult
}

/** Mismas reglas que valida el servidor. Cada función devuelve el mensaje de error o null si está bien. */
object AccountValidator {
    private val email = Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")
    const val MIN_PASSWORD = 8

    fun email(value: String) = when {
        value.isBlank() -> "Escribe el correo de la familia."
        !email.matches(value.trim()) || value.trim().length > 120 -> "Escribe un correo válido."
        else -> null
    }
    fun newPassword(value: String) = when {
        value.length < MIN_PASSWORD -> "Usa al menos $MIN_PASSWORD caracteres."
        value.length > 128 -> "Usa hasta 128 caracteres."
        else -> null
    }
    fun familyName(value: String) = when {
        value.isBlank() -> "Escribe el nombre de la familia."
        value.trim().length > 60 -> "Usa hasta 60 caracteres."
        else -> null
    }
    fun profileName(value: String) = when {
        value.isBlank() -> "Escribe un nombre."
        value.trim().length > 30 -> "Usa hasta 30 caracteres."
        else -> null
    }
}
