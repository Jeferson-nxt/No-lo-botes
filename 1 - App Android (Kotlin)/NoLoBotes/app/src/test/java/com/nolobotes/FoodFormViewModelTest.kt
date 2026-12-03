package com.nolobotes

import androidx.lifecycle.SavedStateHandle
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.InventoryRepository
import com.nolobotes.domain.repository.ServiceCheck
import com.nolobotes.domain.repository.SyncRepository
import com.nolobotes.viewmodel.FoodFormViewModel
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.test.*
import org.junit.*
import org.junit.Assert.*

@OptIn(ExperimentalCoroutinesApi::class)
class FoodFormViewModelTest {
    private val dispatcher = StandardTestDispatcher()
    @Before fun setup() { Dispatchers.setMain(dispatcher) }
    @After fun cleanup() { Dispatchers.resetMain() }
    @Test fun invalidInputNeverReachesRepository() = runTest(dispatcher) {
        val repository = FakeRepository()
        val sync = FakeSync()
        val vm = FoodFormViewModel(repository, sync, SavedStateHandle())
        runCurrent(); vm.save(); runCurrent()
        assertEquals(0, repository.saves)
        assertEquals("Sin guardar no se envía nada al servidor", 0, sync.requests)
        assertNotNull(vm.uiState.value.error)
    }
    @Test fun doubleTapSavesOnlyOnce() = runTest(dispatcher) {
        val repository = FakeRepository()
        val sync = FakeSync()
        val vm = FoodFormViewModel(repository, sync, SavedStateHandle())
        runCurrent()
        vm.change(vm.uiState.value.input.copy(name = "Arroz", quantity = "2"))
        vm.save(); vm.save(); advanceUntilIdle()
        assertEquals(1, repository.saves)
        assertEquals("Guardado en Room, se pide respaldarlo una vez", 1, sync.requests)
        assertTrue(vm.uiState.value.saved)
    }
    @Test fun quickExpiryCountsFromEntryDate() = runTest(dispatcher) {
        val vm = FoodFormViewModel(FakeRepository(), FakeSync(), SavedStateHandle())
        runCurrent()
        vm.change(vm.uiState.value.input.copy(entryDate = "2026-10-14"))
        vm.expiresIn(7)
        assertEquals("2026-10-21", vm.uiState.value.input.expirationDate)
    }
    private class FakeRepository : InventoryRepository {
        var saves = 0
        override fun observeFoods(): Flow<List<Food>> = flowOf(emptyList())
        override fun observeHistory(): Flow<List<Movement>> = flowOf(emptyList())
        override suspend fun getFood(id: String): Food? = null
        override suspend fun saveFood(food: Food, isNew: Boolean) { delay(20); saves++ }
        override suspend fun retireFood(id: String, outcome: Outcome, quantity: Double) = Unit
    }
    private class FakeSync : SyncRepository {
        override val status = MutableStateFlow(SyncStatus())
        var requests = 0
        override fun requestSync() { requests++ }
        override suspend fun syncNow() = SyncReport(at = 0)
        override suspend fun deleteFood(id: String): DeleteResult = DeleteResult.Deleted("", 200)
        override suspend fun checkServer(probe: ServerProbe) = ServiceCheck("GET", "estado", 200, 1, "OK")
        override suspend fun clearLocalData() = Unit
    }
}
