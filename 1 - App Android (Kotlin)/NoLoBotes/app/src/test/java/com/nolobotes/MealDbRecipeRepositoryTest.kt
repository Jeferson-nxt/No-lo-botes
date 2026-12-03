package com.nolobotes

import com.nolobotes.data.local.RecipeCache
import com.nolobotes.data.remote.IngredientTranslator
import com.nolobotes.data.remote.MealDbApi
import com.nolobotes.data.repository.MealDbRecipeRepository
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import kotlinx.coroutines.test.runTest
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.SocketPolicy
import org.junit.*
import org.junit.Assert.*
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory

/** API REST simulada con MockWebServer: GET, query, JSON, códigos HTTP y respaldo en caché. */
class MealDbRecipeRepositoryTest {
    private lateinit var server: MockWebServer
    private lateinit var cache: MemoryCache
    private lateinit var repository: MealDbRecipeRepository
    @Before fun setup() {
        server = MockWebServer(); server.start()
        val api = Retrofit.Builder().baseUrl(server.url("/api/json/v1/1/"))
            .addConverterFactory(GsonConverterFactory.create()).build().create(MealDbApi::class.java)
        cache = MemoryCache()
        repository = MealDbRecipeRepository(api, cache) { 1_000L }
    }
    @After fun cleanup() { server.shutdown() }

    @Test fun translatesQueryAndMapsJson200() = runTest {
        server.enqueue(MockResponse().setBody(
            """{"meals":[{"idMeal":"52795","strMeal":"Chicken Handi","strMealThumb":"https://img/x.jpg","strArea":"India"}]}"""))
        val result = repository.search("Pechugas de pollo") as RecipeResult.Success
        val request = server.takeRequest()
        assertEquals("GET", request.method)
        assertEquals("/api/json/v1/1/filter.php?i=chicken_breast", request.path)
        assertEquals(DataOrigin.NETWORK, result.origin)
        assertEquals(Recipe("52795", "Chicken Handi", "https://img/x.jpg", "India"), result.recipes.single())
        assertEquals(1, cache.searches["chicken_breast"]!!.first.size)
    }
    @Test fun nullMealsMeansNoResults() = runTest {
        server.enqueue(MockResponse().setBody("""{"meals":null}"""))
        assertTrue((repository.search("zzz") as RecipeResult.Success).recipes.isEmpty())
    }
    @Test fun httpErrorsKeepTheirCode() = runTest {
        for (code in listOf(404, 429, 500, 503)) {
            server.enqueue(MockResponse().setResponseCode(code))
            val failure = repository.search("arroz") as RecipeResult.Failure
            assertEquals(code, failure.httpCode)
            assertTrue(failure.message.contains("$code"))
        }
    }
    @Test fun offlineFallsBackToLastSavedSearch() = runTest {
        server.enqueue(MockResponse().setBody("""{"meals":[{"idMeal":"1","strMeal":"Rice pot"}]}"""))
        repository.search("arroz")
        server.enqueue(MockResponse().setSocketPolicy(SocketPolicy.DISCONNECT_AT_START))
        val offline = repository.search("Arroz") as RecipeResult.Success
        assertEquals(DataOrigin.CACHE, offline.origin)
        assertEquals("Rice pot", offline.recipes.single().title)
        assertEquals(1_000L, offline.savedAt)
    }
    @Test fun offlineWithoutCacheIsAControlledFailure() = runTest {
        server.enqueue(MockResponse().setSocketPolicy(SocketPolicy.DISCONNECT_AT_START))
        assertNull((repository.search("tomate") as RecipeResult.Failure).httpCode)
    }
    @Test fun invalidJsonDoesNotCrash() = runTest {
        server.enqueue(MockResponse().setBody("<html>no es json</html>"))
        val failure = repository.search("tomate") as RecipeResult.Failure
        assertEquals("Un JSON roto no es «sin conexión»", "El servicio devolvió datos no válidos.", failure.message)
    }
    @Test fun detailReadsIngredientPairsAndIsCached() = runTest {
        server.enqueue(MockResponse().setBody("""{"meals":[{"idMeal":"7","strMeal":"Soup","strInstructions":"Boil.",
            "strIngredient1":"Tomato","strMeasure1":"2","strIngredient2":"","strMeasure2":"",
            "strIngredient3":"Salt","strMeasure3":"pinch","strIngredient4":null}]}"""))
        val first = repository.detail("7") as RecipeDetailResult.Success
        assertEquals("/api/json/v1/1/lookup.php?i=7", server.takeRequest().path)
        assertEquals(listOf(RecipeIngredient("Tomato", "2"), RecipeIngredient("Salt", "pinch")), first.detail.ingredients)
        val second = repository.detail("7") as RecipeDetailResult.Success
        assertEquals(DataOrigin.CACHE, second.origin)
        assertEquals(1, server.requestCount)
    }
    @Test fun translatorHandlesPluralsAccentsAndPhrases() {
        assertEquals("lime" to true, IngredientTranslator.toApi("Limones"))
        assertEquals("milk" to true, IngredientTranslator.toApi("Leche evaporada"))
        assertEquals("mushrooms" to true, IngredientTranslator.toApi("Champiñones"))
        assertEquals("orange" to true, IngredientTranslator.toApi("jugo de naranja"))
        assertEquals("beef" to true, IngredientTranslator.toApi("carne de res"))
        assertEquals("salmon" to true, IngredientTranslator.toApi("SALMÓN"))
        assertEquals("green_curry" to false, IngredientTranslator.toApi("green curry"))
    }

    private class MemoryCache : RecipeCache {
        val searches = mutableMapOf<String, Pair<List<Recipe>, Long>>()
        val details = mutableMapOf<String, RecipeDetail>()
        override suspend fun saveSearch(term: String, recipes: List<Recipe>, now: Long) { searches[term] = recipes to now }
        override suspend fun search(term: String) = searches[term]?.let { it.first to it.second } ?: (emptyList<Recipe>() to null)
        override suspend fun saveDetail(detail: RecipeDetail, now: Long) { details[detail.id] = detail }
        override suspend fun detail(id: String) = details[id]
    }
}
