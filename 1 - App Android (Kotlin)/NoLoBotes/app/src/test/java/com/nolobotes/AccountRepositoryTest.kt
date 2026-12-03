package com.nolobotes

import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import com.nolobotes.data.local.datastore.SessionStore
import com.nolobotes.data.remote.RetrofitClient
import com.nolobotes.data.remote.server.PerfilDto
import com.nolobotes.data.remote.server.SesionDto
import com.nolobotes.data.remote.server.FamiliaDto
import com.nolobotes.data.remote.server.toSessionOrNull
import com.nolobotes.data.repository.ServerAccountRepository
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.FirebaseSignIn
import com.nolobotes.domain.repository.FirebaseTokenResult
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import okhttp3.mockwebserver.*
import org.junit.*
import org.junit.Assert.*
import org.junit.rules.TemporaryFolder
import java.util.concurrent.CopyOnWriteArrayList

/** Ingreso, perfiles y cierre de sesión contra DataStore real y un servidor simulado. */
class AccountRepositoryTest {
    @get:Rule val folder = TemporaryFolder()
    private lateinit var server: MockWebServer
    private lateinit var scope: CoroutineScope
    private lateinit var store: SessionStore
    private lateinit var account: ServerAccountRepository
    private var wiped = 0
    private var familyOnLogin = "f1"
    private var signInCode = 200
    private var offline = false
    private var firebaseResult: FirebaseTokenResult = FirebaseTokenResult.Token("token-firebase")
    private var firebaseClosed = 0
    private val firebase = object : FirebaseSignIn {
        override suspend fun idToken(email: String, password: String) = firebaseResult
        override fun signOut() { firebaseClosed++ }
    }
    private val requests = CopyOnWriteArrayList<RecordedRequest>()

    private fun session(family: String) = """{"token":"tok-$family","familia":{"id":"$family","nombre":"Familia $family",
        "correo":"$family@test.pe"},"perfiles":[{"id":"p1","nombre":"Ana"},{"id":"p2","nombre":"Luis"}]}"""

    @Before fun setup() {
        server = MockWebServer()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                requests += request
                if (offline) return MockResponse().setSocketPolicy(SocketPolicy.DISCONNECT_AT_START)
                return when (request.path) {
                    "/api/auth/ingreso" ->
                        if (signInCode == 200) MockResponse().setBody(session(familyOnLogin))
                        else MockResponse().setResponseCode(signInCode).setBody("""{"error":"Correo o contraseña incorrectos"}""")
                    "/api/auth/firebase" -> MockResponse().setResponseCode(201).setBody(session(familyOnLogin))
                    "/api/auth/registro" -> MockResponse().setResponseCode(409).setBody("""{"error":"Ya existe una familia con ese correo"}""")
                    "/api/perfiles" -> MockResponse().setResponseCode(201).setBody("""{"id":"p3","nombre":"Sofía"}""")
                    "/api/auth/salir" -> MockResponse().setBody("""{"mensaje":"Sesión cerrada"}""")
                    else -> MockResponse().setResponseCode(404)
                }
            }
        }
        server.start()
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        store = SessionStore(PreferenceDataStoreFactory.create(scope = scope) { folder.newFile("sesion.preferences_pb").also { it.delete() } })
        account = ServerAccountRepository(store, RetrofitClient.server(server.url("/api/").toString(), store), { wiped++ }, scope, firebase)
    }
    @After fun cleanup() { scope.cancel(); runCatching { server.shutdown() } }

    private suspend inline fun <reified T : AccountState> awaitState(): T =
        withTimeout(5_000) { account.state.first { it is T } as T }
    private fun request(path: String) = requests.first { it.path == path }

    @Test fun signInAsksWhoYouAreAndTheChosenProfileIsTheAuthor() = runBlocking {
        awaitState<AccountState.SignedOut>()
        assertEquals(AccountResult.Success, account.signIn(" f1@test.pe ", "Demo1234"))
        assertEquals(listOf("Ana", "Luis"), awaitState<AccountState.ChooseProfile>().session.profiles.map { it.name })
        account.chooseProfile("p2")
        assertEquals("Luis", awaitState<AccountState.Ready>().profile.name)
        assertTrue(request("/api/auth/ingreso").body.readUtf8().contains("\"correo\":\"f1@test.pe\""))
        assertNull(request("/api/auth/ingreso").getHeader("Authorization"))
    }

    @Test fun wrongPasswordShowsAPlainMessageAndOpensNothing() = runBlocking {
        awaitState<AccountState.SignedOut>()
        signInCode = 401
        assertEquals(AccountResult.Failure("Correo o contraseña incorrectos."), account.signIn("f1@test.pe", "mala"))
        assertTrue(account.state.value is AccountState.SignedOut)
        assertEquals(0, wiped)
    }

    @Test fun firebaseSignInSendsOnlyTheIdTokenToTheServer() = runBlocking {
        awaitState<AccountState.SignedOut>()
        assertEquals(AccountResult.Success, account.signInWithFirebase("f1@test.pe", "Demo1234"))
        awaitState<AccountState.ChooseProfile>()
        assertEquals("""{"idToken":"token-firebase"}""", request("/api/auth/firebase").body.readUtf8())
        account.signOut()
        assertEquals(1, firebaseClosed)
    }

    @Test fun firebaseRejectionNeverReachesTheServer() = runBlocking {
        awaitState<AccountState.SignedOut>()
        firebaseResult = FirebaseTokenResult.Failure("Correo o contraseña incorrectos en Firebase.")
        assertEquals(AccountResult.Failure("Correo o contraseña incorrectos en Firebase."),
            account.signInWithFirebase("f1@test.pe", "mala"))
        assertTrue(requests.isEmpty())
    }

    @Test fun registerReportsAnEmailAlreadyInUse() = runBlocking {
        val result = account.register("Familia", "f1@test.pe", "Demo1234", "Ana")
        assertEquals(AccountResult.Failure("Ya existe una familia con ese correo."), result)
    }

    @Test fun switchProfileGoesBackToThePickerWithoutClosingTheAccount() = runBlocking {
        account.signIn("f1@test.pe", "Demo1234")
        account.chooseProfile("p1")
        awaitState<AccountState.Ready>()
        account.switchProfile()
        awaitState<AccountState.ChooseProfile>()
        assertEquals(0, wiped)
    }

    @Test fun addedProfileAppearsInTheListAndSendsTheToken() = runBlocking {
        account.signIn("f1@test.pe", "Demo1234")
        assertEquals(AccountResult.Success, account.addProfile("Sofía"))
        val names = withTimeout(5_000) {
            account.state.first { it is AccountState.ChooseProfile && it.session.profiles.size == 3 } as AccountState.ChooseProfile
        }.session.profiles.map { it.name }
        assertEquals(listOf("Ana", "Luis", "Sofía"), names)
        assertEquals("Bearer tok-f1", request("/api/perfiles").getHeader("Authorization"))
    }

    @Test fun expiredSessionKeepsLocalDataForTheSameFamily() = runBlocking {
        account.signIn("f1@test.pe", "Demo1234")
        awaitState<AccountState.ChooseProfile>()
        store.expired("tok-f1")
        awaitState<AccountState.SignedOut>()
        assertEquals(0, wiped)
        account.signIn("f1@test.pe", "Demo1234")
        awaitState<AccountState.ChooseProfile>()
        assertEquals(0, wiped)
    }

    @Test fun anotherFamilyOnTheSamePhoneDoesNotInheritLocalData() = runBlocking {
        account.signIn("f1@test.pe", "Demo1234")
        awaitState<AccountState.ChooseProfile>()
        store.expired("tok-f1")
        awaitState<AccountState.SignedOut>()
        familyOnLogin = "f2"
        account.signIn("f2@test.pe", "Demo1234")
        assertEquals("f2", awaitState<AccountState.ChooseProfile>().session.family.id)
        assertEquals(1, wiped)
    }

    @Test fun firstSignInKeepsWhatWasAlreadyOnThePhone() = runBlocking {
        account.signIn("f1@test.pe", "Demo1234")
        awaitState<AccountState.ChooseProfile>()
        assertEquals(0, wiped)
    }

    @Test fun signOutWithoutInternetStillClosesAndWipesThePhone() = runBlocking {
        account.signIn("f1@test.pe", "Demo1234")
        awaitState<AccountState.ChooseProfile>()
        offline = true
        account.signOut()
        awaitState<AccountState.SignedOut>()
        assertEquals(1, wiped)
        assertNull(store.lastFamilyId())
        assertNull(store.token())
    }

    @Test fun aRejectedTokenClosesTheSession() = runBlocking {
        account.signIn("f1@test.pe", "Demo1234")
        awaitState<AccountState.ChooseProfile>()
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest) =
                MockResponse().setResponseCode(401).setBody("""{"error":"Tu sesión terminó. Inicia sesión otra vez"}""")
        }
        assertTrue(account.addProfile("Sofía") is AccountResult.Failure)
        awaitState<AccountState.SignedOut>()
        assertEquals("f1", store.lastFamilyId())
    }

    @Test fun profileListSurvivesBeingStored() {
        val profiles = listOf(Profile("p1", "Ana María"), Profile("p2", "Luis\tJr"))
        assertEquals(listOf(Profile("p1", "Ana María"), Profile("p2", "Luis Jr")),
            SessionStore.decodeProfiles(SessionStore.encodeProfiles(profiles)))
        assertEquals(emptyList<Profile>(), SessionStore.decodeProfiles(""))
    }

    @Test fun anIncompleteServerAnswerDoesNotOpenASession() {
        val family = FamiliaDto("f1", "Familia", "f@test.pe")
        val perfiles = listOf(PerfilDto("p1", "Ana"), PerfilDto(null, "sin id"))
        assertNull(SesionDto(null, family, perfiles).toSessionOrNull())
        assertNull(SesionDto("t", null, perfiles).toSessionOrNull())
        assertEquals(listOf(Profile("p1", "Ana")), SesionDto("t", family, perfiles).toSessionOrNull()!!.profiles)
    }

    @Test fun savedProfileThatNoLongerExistsAsksAgain() {
        val session = AccountSession("t", FamilyAccount("f", "F", "f@t.pe"), listOf(Profile("p1", "Ana")), "borrado")
        assertNull(session.activeProfile)
    }

    @Test fun validatorsMatchTheServerRules() {
        assertNotNull(AccountValidator.email("sin-arroba"))
        assertNull(AccountValidator.email(" ana@casa.pe "))
        assertNotNull(AccountValidator.newPassword("corta"))
        assertNull(AccountValidator.newPassword("Demo1234"))
        assertNotNull(AccountValidator.familyName("  "))
        assertNotNull(AccountValidator.profileName("x".repeat(31)))
        assertNull(AccountValidator.profileName("Ana"))
    }
}
