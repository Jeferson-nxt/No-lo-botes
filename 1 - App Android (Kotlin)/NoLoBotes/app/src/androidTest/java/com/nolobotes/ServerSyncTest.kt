package com.nolobotes

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.nolobotes.data.local.NoLoBotesDatabase
import com.nolobotes.data.remote.server.NoLoBotesApiService
import com.nolobotes.data.repository.OfflineInventoryRepository
import com.nolobotes.data.repository.ServerSyncRepository
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.ConnectivityObserver
import com.nolobotes.domain.repository.SyncScheduler
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOf
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory
import java.time.LocalDate

/** Sincronización completa con Room real y un servidor simulado (MockWebServer): POST, PUT, GET, DELETE y fallas. */
@RunWith(AndroidJUnit4::class)
class ServerSyncTest {
    private lateinit var db: NoLoBotesDatabase
    private lateinit var server: MockWebServer
    private lateinit var scope: CoroutineScope
    private lateinit var inventory: OfflineInventoryRepository
    private lateinit var sync: ServerSyncRepository
    private var retries = 0
    private val today = LocalDate.now()
    private val a = "6f1c2a10-0001-4a8e-9b1a-0000000000a1"
    private val b = "6f1c2a10-0001-4a8e-9b1a-0000000000b2"
    private val m = "3b9e5c20-0002-4c7d-8e2f-0000000000c3"

    @Before fun setup() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        db = Room.inMemoryDatabaseBuilder(context, NoLoBotesDatabase::class.java)
            .addCallback(NoLoBotesDatabase.seedCallback).build()
        server = MockWebServer(); server.start()
        val api = Retrofit.Builder().baseUrl(server.url("/api/")).addConverterFactory(GsonConverterFactory.create())
            .build().create(NoLoBotesApiService::class.java)
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        val online = object : ConnectivityObserver { override val isOnline = flowOf(true) }
        val scheduler = object : SyncScheduler { override fun scheduleRetry() { retries++ } }
        sync = ServerSyncRepository(db, api, online, scheduler, scope)
        inventory = OfflineInventoryRepository(db)
    }
    @After fun cleanup() { scope.cancel(); db.close(); runCatching { server.shutdown() } }

    private fun food(id: String, quantity: Double = 2.0) =
        Food(id, 1, "Manzana", quantity, "unidad", "Despensa", today, today.plusDays(3))
    private fun reply(body: String, code: Int = 200) = server.enqueue(MockResponse().setResponseCode(code).setBody(body))
    private suspend fun stateOf(id: String) = inventory.getFood(id)?.syncState
    private fun request() = server.takeRequest().let { Triple(it.method, it.path, it.body.readUtf8()) }

    /** Sube [id] por primera vez: GET alimentos [], POST 201, GET movimientos []. */
    private suspend fun firstUpload(id: String) {
        reply("[]"); reply("{}", 201); reply("[]")
        sync.syncNow()
        repeat(3) { request() }
    }

    @Test fun theActiveProfileTravelsAsAuthorAndAnEditDoesNotChangeIt() = runBlocking {
        val ana = OfflineInventoryRepository(db) { Profile("p-ana", "Ana") }
        val luis = OfflineInventoryRepository(db) { Profile("p-luis", "Luis") }
        ana.saveFood(food(a), true)
        assertEquals("Ana", ana.getFood(a)?.registeredBy)
        reply("[]"); reply("{}", 201); reply("[]")
        sync.syncNow()
        request()
        assertTrue(request().third.contains("\"perfilId\":\"p-ana\""))
        request()
        // Luis corrige la cantidad y luego retira una parte: Ana sigue siendo quien lo registró.
        luis.saveFood(food(a, quantity = 3.0), false)
        assertEquals("Ana", luis.getFood(a)?.registeredBy)
        luis.retireFood(a, Outcome.CONSUMIDO, 0.5)
        assertEquals("Luis", luis.observeHistory().first().single().profile)
        reply("[]"); reply("{}"); reply("[]"); reply("{}", 201)
        sync.syncNow()
        request()
        val put = request()
        assertEquals("PUT", put.first)
        assertTrue(put.third.contains("\"perfilId\":\"p-ana\""))
        request()
        val post = request()
        assertEquals("POST /api/movimientos", "${post.first} ${post.second}")
        assertTrue(post.third.contains("\"perfilId\":\"p-luis\""))
    }

    @Test fun authorFromTheServerIsShownOnThisPhone() = runBlocking {
        reply("""[{"id":"$a","categoriaId":1,"nombre":"Arroz","cantidad":1.0,"unidad":"kg","ubicacion":"Despensa",
            "fechaIngreso":"$today","fechaVencimiento":"${today.plusDays(9)}","activo":true,
            "actualizadoEn":"2030-01-01T00:00:00.000Z","registradoPorId":"p-ana","registradoPor":"Ana"}]""")
        reply("""[{"id":"$m","alimentoId":"$a","nombreAlimento":"Arroz","cantidad":0.5,"unidad":"kg","destino":"USADO",
            "fecha":"2030-01-01T00:00:00.000Z","perfilId":"p-luis","perfil":"Luis"}]""")
        assertNull(sync.syncNow().problem)
        assertEquals("Ana", inventory.getFood(a)?.registeredBy)
        assertEquals("Luis", inventory.observeHistory().first().single().profile)
    }

    @Test fun clearLocalDataEmptiesFoodsAndRetires() = runBlocking {
        inventory.saveFood(food(a), true)
        inventory.retireFood(a, Outcome.CONSUMIDO, 0.5)
        sync.clearLocalData()
        assertNull(inventory.getFood(a))
        assertTrue(inventory.observeHistory().first().isEmpty())
    }

    @Test fun withoutASessionNothingIsSent() = runBlocking {
        val closed = ServerSyncRepository(db, Retrofit.Builder().baseUrl(server.url("/api/"))
            .addConverterFactory(GsonConverterFactory.create()).build().create(NoLoBotesApiService::class.java),
            object : ConnectivityObserver { override val isOnline = flowOf(true) },
            object : SyncScheduler { override fun scheduleRetry() { retries++ } }, scope, hasSession = { false })
        inventory.saveFood(food(a), true)
        closed.syncNow()
        assertEquals(0, server.requestCount)
        assertEquals(SyncState.LOCAL, stateOf(a))
    }

    @Test fun newFoodIsPostedAndMarkedSynced() = runBlocking {
        inventory.saveFood(food(a), true)
        assertEquals(SyncState.LOCAL, stateOf(a))
        reply("[]"); reply("{}", 201); reply("[]")
        val report = sync.syncNow()
        assertNull(report.problem)
        assertEquals(listOf(SyncChange(SyncAction.CREADO, "Manzana", 201)), report.changes)
        assertEquals("/api/alimentos?estado=todos", request().second)
        val (method, path, body) = request()
        assertEquals("POST /api/alimentos", "$method $path")
        assertTrue(body.contains("\"id\":\"$a\""))
        assertTrue(body.contains("\"fechaVencimiento\":\"${today.plusDays(3)}\""))
        assertEquals("/api/movimientos", request().second)
        assertEquals(SyncState.SINCRONIZADO, stateOf(a))
    }

    @Test fun editIsPutAndA404RecreatesTheFood() = runBlocking {
        inventory.saveFood(food(a), true)
        firstUpload(a)
        inventory.saveFood(food(a, quantity = 3.0), false)
        assertEquals(SyncState.PENDIENTE, stateOf(a))
        reply("[]"); reply("""{"error":"No existe un alimento con id $a"}""", 404); reply("{}", 201); reply("[]")
        val report = sync.syncNow()
        assertEquals(listOf(SyncChange(SyncAction.RECREADO, "Manzana", 201)), report.changes)
        request()
        val (method, path, body) = request()
        assertEquals("PUT /api/alimentos/$a", "$method $path")
        assertTrue(body.contains("\"cantidad\":3.0"))
        assertEquals("POST", request().first)
        assertEquals(SyncState.SINCRONIZADO, stateOf(a))
    }

    @Test fun retireUploadsTheFoodStateAndTheMovement() = runBlocking {
        inventory.saveFood(food(a), true)
        firstUpload(a)
        inventory.retireFood(a, Outcome.CONSUMIDO, 0.5)
        reply("[]"); reply("{}"); reply("[]"); reply("{}", 201)
        val report = sync.syncNow()
        assertEquals(listOf(SyncAction.ACTUALIZADO, SyncAction.RETIRO), report.changes.map { it.action })
        request()
        assertTrue(request().third.contains("\"cantidad\":1.5"))
        request()
        val (method, path, body) = request()
        assertEquals("POST /api/movimientos", "$method $path")
        assertTrue(body.contains("\"destino\":\"CONSUMIDO\""))
        assertEquals(0, sync.status.first { !it.syncing && it.pending == 0 }.pending)
    }

    @Test fun foodsAndRetiresOnlyOnTheServerAreDownloaded() = runBlocking {
        reply("""[{"id":"$b","categoriaId":5,"nombre":"Arroz","cantidad":5,"unidad":"kg","ubicacion":"Despensa",
            "fechaIngreso":"$today","fechaVencimiento":"${today.plusDays(90)}","activo":true}]""")
        reply("""[{"id":"$m","alimentoId":"$b","nombreAlimento":"Arroz","cantidad":1,"unidad":"kg",
            "destino":"USADO","fecha":"2026-10-18T15:30:00Z"}]""")
        val report = sync.syncNow()
        assertEquals(setOf(SyncAction.DESCARGADO, SyncAction.RETIRO_DESCARGADO), report.changes.map { it.action }.toSet())
        assertEquals("Arroz", inventory.observeFoods().first().single().name)
        assertEquals(Outcome.USADO, inventory.observeHistory().first().single().outcome)
        assertEquals(SyncState.SINCRONIZADO, stateOf(b))
    }

    @Test fun withoutServerChangesStayPendingAndARetryIsScheduled() = runBlocking {
        inventory.saveFood(food(a), true)
        server.shutdown()
        val report = sync.syncNow()
        assertEquals(SyncProblemKind.SIN_SERVIDOR, report.problem?.kind)
        assertEquals(SyncState.LOCAL, stateOf(a))
        assertEquals(1, retries)
        assertEquals(1, sync.status.first { !it.syncing && it.lastReport != null }.pending)
    }

    @Test fun deleteFollowsTheBusinessRule() = runBlocking {
        // Respaldado: DELETE 200 y se borra del teléfono.
        inventory.saveFood(food(a), true)
        firstUpload(a)
        reply("""{"mensaje":"Alimento \"Manzana\" eliminado","id":"$a"}""")
        assertEquals(DeleteResult.Deleted("Manzana", 200), sync.deleteFood(a))
        assertEquals("DELETE /api/alimentos/$a", request().let { "${it.first} ${it.second}" })
        assertNull(inventory.getFood(a))
        // Nunca subido: solo se borra del teléfono, sin solicitud.
        inventory.saveFood(food(b), true)
        assertEquals(DeleteResult.Deleted("Manzana", null), sync.deleteFood(b))
        // Con retiros: no se envía el DELETE.
        inventory.saveFood(food(a), true)
        inventory.retireFood(a, Outcome.CONSUMIDO, 1.0)
        assertTrue(sync.deleteFood(a) is DeleteResult.Blocked)
        assertEquals(4, server.requestCount)
    }
}
