package com.nolobotes

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.nolobotes.data.local.NoLoBotesDatabase
import com.nolobotes.data.local.RoomRecipeCache
import com.nolobotes.data.repository.OfflineInventoryRepository
import com.nolobotes.domain.model.*
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import java.time.LocalDate

@RunWith(AndroidJUnit4::class)
class InventoryPersistenceTest {
    private lateinit var context: Context
    private lateinit var db: NoLoBotesDatabase
    private val name = "test-nolobotes.db"
    private fun open() = Room.databaseBuilder(context, NoLoBotesDatabase::class.java, name)
        .addCallback(NoLoBotesDatabase.seedCallback).build()
    @Before fun setup() {
        context = ApplicationProvider.getApplicationContext(); context.deleteDatabase(name); db = open()
    }
    @After fun cleanup() { db.close(); context.deleteDatabase(name) }

    @Test fun persistsPartialThenFullRetire() = runBlocking {
        val today = LocalDate.now()
        val food = Food("test", 1, "Manzana", 2.0, "unidad", "Despensa", today, today.plusDays(2))
        OfflineInventoryRepository(db).saveFood(food, true)
        db.close(); db = open()
        val repository = OfflineInventoryRepository(db)
        assertEquals("Manzana", repository.observeFoods().first().single().name)
        repository.saveFood(food.copy(quantity = 3.0), false)
        // Retiro parcial: queda 1 en el inventario y un movimiento en el historial.
        repository.retireFood(food.id, Outcome.CONSUMIDO, 2.0)
        assertEquals(1.0, repository.observeFoods().first().single().quantity, 0.0)
        // Retiro del resto: sale del inventario, segundo movimiento.
        repository.retireFood(food.id, Outcome.DESPERDICIADO, 1.0)
        assertTrue(repository.observeFoods().first().isEmpty())
        assertEquals(listOf(Outcome.DESPERDICIADO, Outcome.CONSUMIDO).toSet(),
            repository.observeHistory().first().map { it.outcome }.toSet())
        assertTrue(runCatching { repository.retireFood(food.id, Outcome.USADO, 1.0) }.isFailure)
        assertEquals(2, repository.observeHistory().first().size)
        assertFalse(repository.getFood(food.id)!!.active)
    }
    @Test fun retireMoreThanAvailableWritesNothing() = runBlocking {
        val today = LocalDate.now()
        val repository = OfflineInventoryRepository(db)
        repository.saveFood(Food("x", 3, "Leche", 1.0, "L", "Refrigerador", today, today.plusDays(1)), true)
        assertTrue(runCatching { repository.retireFood("x", Outcome.CONSUMIDO, 1.5) }.isFailure)
        assertEquals(1.0, repository.observeFoods().first().single().quantity, 0.0)
        assertTrue(repository.observeHistory().first().isEmpty())
    }
    @Test fun recipeCacheKeepsInstructionsWhenSearchRepeats() = runBlocking {
        val cache = RoomRecipeCache(db)
        cache.saveDetail(RecipeDetail("1", "Soup", null, "Starter", "Peru", "Boil.",
            listOf(RecipeIngredient("Tomato", "2")), null), 1L)
        cache.saveSearch("tomato", listOf(Recipe("1", "Soup v2", "img", null)), 2L)
        val (found, at) = cache.search("tomato")
        assertEquals("Soup v2", found.single().title)
        assertEquals(2L, at)
        val detail = cache.detail("1")!!
        assertEquals("Boil.", detail.instructions)
        assertEquals("Peru", detail.area)
        assertEquals(1, detail.ingredients.size)
    }
}
