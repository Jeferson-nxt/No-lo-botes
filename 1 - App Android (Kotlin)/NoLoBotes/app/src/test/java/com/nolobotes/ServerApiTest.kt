package com.nolobotes

import com.nolobotes.data.remote.server.*
import com.nolobotes.domain.model.SyncProblemKind
import kotlinx.coroutines.test.runTest
import okhttp3.OkHttpClient
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.junit.*
import org.junit.Assert.*
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory
import java.util.concurrent.TimeUnit

/** API propia con MockWebServer: métodos, rutas y JSON del CRUD, y cómo se clasifican códigos y fallas de red. */
class ServerApiTest {
    private lateinit var server: MockWebServer
    private lateinit var api: NoLoBotesApiService
    private val id = "6f1c2a10-0001-4a8e-9b1a-0000000000aa"
    private val leche = AlimentoRequest(id, 3, "Leche", 1.5, "L", "Refrigerador", "2026-10-18", "2026-10-25", true)
    private val json = """{"id":"$id","categoriaId":3,"categoria":"Lácteos","nombre":"Leche","cantidad":1.5,"unidad":"L",
        "ubicacion":"Refrigerador","fechaIngreso":"2026-10-18","fechaVencimiento":"2026-10-25","activo":true}"""

    @Before fun setup() {
        server = MockWebServer(); server.start()
        api = api(OkHttpClient())
    }
    @After fun cleanup() { runCatching { server.shutdown() } }
    private fun api(client: OkHttpClient) = Retrofit.Builder().baseUrl(server.url("/api/")).client(client)
        .addConverterFactory(GsonConverterFactory.create()).build().create(NoLoBotesApiService::class.java)

    @Test fun crudUsesTheMethodsPathsAndJsonOfTheContract() = runTest {
        server.enqueue(MockResponse().setResponseCode(201).setBody(json))
        val created = apiCall { api.crearAlimento(leche) } as ApiResult.Success
        assertEquals(201, created.code)
        assertEquals("Lácteos", created.data.categoria)
        server.takeRequest().let {
            assertEquals("POST", it.method); assertEquals("/api/alimentos", it.path)
            val body = it.body.readUtf8()
            assertTrue(body.contains("\"id\":\"$id\"")); assertTrue(body.contains("\"fechaIngreso\":\"2026-10-18\""))
        }
        server.enqueue(MockResponse().setBody(json))
        apiCall { api.actualizarAlimento(id, leche.copy(id = null)) }
        server.takeRequest().let {
            assertEquals("PUT", it.method); assertEquals("/api/alimentos/$id", it.path)
            assertFalse("En PUT el id va en la ruta", it.body.readUtf8().contains("\"id\""))
        }
        server.enqueue(MockResponse().setBody("""{"mensaje":"Alimento eliminado","id":"$id"}"""))
        assertEquals(200, (apiCall { api.eliminarAlimento(id) } as ApiResult.Success).code)
        server.takeRequest().let { assertEquals("DELETE", it.method); assertEquals("/api/alimentos/$id", it.path) }
        server.enqueue(MockResponse().setBody("[$json]"))
        assertEquals(1, (apiCall { api.listarAlimentos("todos", null) } as ApiResult.Success).data.size)
        assertEquals("GET /api/alimentos?estado=todos", server.takeRequest().let { "${it.method} ${it.path}" })
    }
    @Test fun httpErrorsKeepTheirCodeAndTheServerMessage() = runTest {
        server.enqueue(MockResponse().setResponseCode(400)
            .setBody("""{"error":"El nombre es obligatorio","detalles":["El nombre es obligatorio"]}"""))
        assertEquals(ApiResult.HttpError(400, "El nombre es obligatorio (400)."), apiCall { api.crearAlimento(leche) })
        server.enqueue(MockResponse().setResponseCode(404).setBody("""{"error":"No existe un alimento con id $id"}"""))
        assertEquals(404, (apiCall { api.obtenerAlimento(id) } as ApiResult.HttpError).code)
        server.enqueue(MockResponse().setResponseCode(409))
        assertEquals("Choca con un dato que ya está en el servidor (409).",
            (apiCall { api.crearAlimento(leche) } as ApiResult.HttpError).message)
        // Una página de error (no JSON) no llega a la pantalla: mensaje propio, sin trazas.
        server.enqueue(MockResponse().setResponseCode(500).setBody("<html>Stack trace…</html>"))
        assertEquals(ApiResult.HttpError(500, "Error interno del servidor (500)."), apiCall { api.estado() })
    }
    @Test fun timeoutNoServerAndInvalidJsonAreControlledFailures() = runTest {
        server.enqueue(MockResponse().setBody("<html>no es json</html>"))
        assertEquals(SyncProblemKind.INESPERADO, (apiCall { api.estado() } as ApiResult.Failure).kind)
        val impatient = api(OkHttpClient.Builder().readTimeout(200, TimeUnit.MILLISECONDS).build())
        server.enqueue(MockResponse().setBody("[]").setHeadersDelay(1, TimeUnit.SECONDS))
        assertEquals(SyncProblemKind.TIEMPO_AGOTADO,
            (apiCall { impatient.listarAlimentos("todos", null) } as ApiResult.Failure).kind)
        server.shutdown()   // backend detenido
        assertEquals(SyncProblemKind.SIN_SERVIDOR, (apiCall { api.estado() } as ApiResult.Failure).kind)
    }
}
