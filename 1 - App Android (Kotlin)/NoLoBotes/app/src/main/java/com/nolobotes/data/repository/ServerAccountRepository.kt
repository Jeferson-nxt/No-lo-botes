package com.nolobotes.data.repository

import com.nolobotes.data.local.datastore.SessionStore
import com.nolobotes.data.remote.server.*
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.AccountRepository
import com.nolobotes.domain.repository.FirebaseSignIn
import com.nolobotes.domain.repository.FirebaseTokenResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch

/**
 * Cuenta de la familia contra el servidor NoLoBotes. La sesión se guarda en DataStore, así que la app abre sin
 * Internet y el perfil activo se puede cambiar sin conexión. Solo el ingreso y agregar un integrante necesitan red.
 */
class ServerAccountRepository(
    private val store: SessionStore,
    private val api: NoLoBotesApiService,
    private val clearLocalData: suspend () -> Unit,
    scope: CoroutineScope,
    private val firebase: FirebaseSignIn
) : AccountRepository {
    override val state: StateFlow<AccountState> = store.session.map { session ->
        when {
            session == null -> AccountState.SignedOut
            session.activeProfile == null -> AccountState.ChooseProfile(session)
            else -> AccountState.Ready(session, session.activeProfile!!)
        }
    }.stateIn(scope, SharingStarted.Eagerly, AccountState.Loading)

    init {
        // Trae los integrantes agregados desde otro teléfono. Sin red se usan los guardados.
        scope.launch {
            if (store.session.first() == null) return@launch
            val result = apiCall { api.sesionActual() }
            if (result is ApiResult.Success) store.saveProfiles(result.data.toProfiles())
        }
    }

    override suspend fun signIn(email: String, password: String) =
        open(apiCall { api.ingresar(IngresoRequest(email.trim(), password)) })

    override suspend fun signInWithFirebase(email: String, password: String) =
        when (val result = firebase.idToken(email.trim(), password)) {
            is FirebaseTokenResult.Token -> open(apiCall { api.ingresarConFirebase(FirebaseRequest(result.value)) })
            is FirebaseTokenResult.Failure -> AccountResult.Failure(result.message)
        }

    override suspend fun register(familyName: String, email: String, password: String, firstProfile: String) =
        open(apiCall { api.registrar(RegistroRequest(familyName.trim(), email.trim(), password, firstProfile.trim())) })

    private suspend fun open(result: ApiResult<SesionDto>): AccountResult = when (result) {
        is ApiResult.Success -> {
            val session = result.data.toSessionOrNull()
            if (session == null) AccountResult.Failure("El servidor devolvió datos no válidos.")
            else {
                // Otra familia en este teléfono: sus datos no deben subirse a esta cuenta.
                val last = store.lastFamilyId()
                if (last != null && last != session.family.id) clearLocalData()
                store.save(session)
                AccountResult.Success
            }
        }
        is ApiResult.HttpError -> AccountResult.Failure(plain(result.message))
        is ApiResult.Failure -> AccountResult.Failure(result.message)
    }

    /** "Correo o contraseña incorrectos (401)." → sin el código, que aquí no le sirve a la familia. */
    private fun plain(message: String) = message.replace(Regex(" \\(\\d{3}\\)\\.$"), ".")

    override suspend fun addProfile(name: String): AccountResult =
        when (val r = apiCall { api.crearPerfil(PerfilRequest(name.trim())) }) {
            is ApiResult.Success -> {
                val created = r.data.toProfileOrNull()
                if (created == null) AccountResult.Failure("El servidor devolvió datos no válidos.")
                else {
                    val profiles = store.session.first()?.profiles.orEmpty()
                    store.saveProfiles(profiles + created)
                    AccountResult.Success
                }
            }
            is ApiResult.HttpError -> AccountResult.Failure(plain(r.message))
            is ApiResult.Failure -> AccountResult.Failure(r.message)
        }

    override suspend fun chooseProfile(id: String) = store.setActiveProfile(id)
    override suspend fun switchProfile() = store.setActiveProfile(null)

    override suspend fun signOut() {
        // Sin conexión también se cierra en el teléfono; el token vence solo en el servidor.
        apiCall { api.salir() }
        firebase.signOut()
        clearLocalData()
        store.clear()
    }
}
