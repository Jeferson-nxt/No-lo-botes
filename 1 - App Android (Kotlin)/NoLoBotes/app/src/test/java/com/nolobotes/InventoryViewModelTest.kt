package com.nolobotes

import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import com.nolobotes.viewmodel.InventoryViewModel
import com.nolobotes.viewmodel.ServerUiState
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.test.*
import org.junit.*
import org.junit.Assert.*
import java.time.LocalDate

@OptIn(ExperimentalCoroutinesApi::class)
class InventoryViewModelTest {
    private val dispatcher = StandardTestDispatcher()
    private val today = LocalDate.of(2026, 10, 14)
    @Before fun setup() { Dispatchers.setMain(dispatcher) }
    @After fun cleanup() { Dispatchers.resetMain() }

    private fun food(id: String, name: String, days: Long, place: String = "Despensa", qty: Double = 2.0) =
        Food(id, 1, name, qty, "unidad", place, today.minusDays(3), today.plusDays(days))

    @Test fun filtersAndSummaryComeFromUiState() = runTest(dispatcher) {
        val repo = FakeInventory(listOf(food("1", "Yogur", 1, "Refrigerador"), food("2", "Arroz", 30),
            food("3", "Pan", -1)))
        val vm = InventoryViewModel(repo, FakeSettings(), FakeSync(), flowOf(today))
        runCurrent()
        val start = vm.uiState.value
        assertEquals(listOf("Pan", "Yogur", "Arroz"), start.foods.map { it.food.name })
        assertEquals(3, start.summary.total); assertEquals(1, start.summary.expired); assertEquals(2, start.summary.urgent)
        vm.toggleUrgent(); runCurrent()
        assertEquals(listOf("Pan", "Yogur"), vm.uiState.value.foods.map { it.food.name })
        vm.selectLocation("Refrigerador"); runCurrent()
        assertEquals(listOf("Yogur"), vm.uiState.value.foods.map { it.food.name })
    }
    @Test fun retireDialogValidatesBeforeCallingRepository() = runTest(dispatcher) {
        val repo = FakeInventory(listOf(food("1", "Leche", 2, qty = 1.0)))
        val sync = FakeSync()
        val vm = InventoryViewModel(repo, FakeSettings(), sync, flowOf(today))
        runCurrent()
        vm.openRetire("1"); runCurrent()
        assertEquals("1", vm.uiState.value.retire?.quantity)
        vm.changeRetire(quantity = "3"); vm.confirmRetire(); runCurrent()
        assertNotNull(vm.uiState.value.retire?.error)
        assertTrue(repo.retired.isEmpty())
        vm.changeRetire(quantity = "0,5", outcome = Outcome.USADO); vm.confirmRetire(); advanceUntilIdle()
        assertEquals(listOf(Triple("1", Outcome.USADO, 0.5)), repo.retired)
        assertNull(vm.uiState.value.retire)
        assertTrue(vm.uiState.value.message!!.contains("Leche"))
        assertEquals("Al abrir y después del retiro", 2, sync.requests)
    }
    @Test fun openingInventoryQueriesServerWithoutDuplicates() = runTest(dispatcher) {
        val sync = FakeSync()
        val vm = InventoryViewModel(FakeInventory(emptyList()), FakeSettings(), sync, flowOf(today))
        runCurrent()
        assertEquals(1, sync.requests)
        sync.status.value = SyncStatus(online = false, pending = 2); runCurrent()
        assertEquals(ServerUiState.Offline("Sin conexión a Internet.", 2), vm.uiState.value.server)
        vm.syncNow()
        assertEquals(2, sync.requests)
        sync.status.value = SyncStatus(syncing = true); runCurrent()
        vm.syncNow()
        assertEquals("Mientras sincroniza no se envía otra", 2, sync.requests)
        sync.status.value = SyncStatus(lastReport = SyncReport(listOf(SyncChange(SyncAction.CREADO, "Pan", 201)), at = 5))
        runCurrent()
        assertEquals("«Pan» se respaldó en el servidor (POST 201).", vm.uiState.value.message)
    }
    @Test fun deleteNeedsConfirmationAndShowsTheServerResult() = runTest(dispatcher) {
        val sync = FakeSync()
        val vm = InventoryViewModel(FakeInventory(listOf(food("1", "Leche", 2))), FakeSettings(), sync, flowOf(today))
        runCurrent()
        vm.askDelete("1"); runCurrent()
        assertEquals("Leche", vm.uiState.value.delete?.foodName)
        vm.dismissDelete(); runCurrent()
        assertNull(vm.uiState.value.delete)
        assertTrue("Cancelar no envía nada", sync.deleted.isEmpty())
        sync.next = DeleteResult.Blocked("Tiene retiros registrados.")
        vm.askDelete("1"); vm.confirmDelete(); advanceUntilIdle()
        assertEquals("Tiene retiros registrados.", vm.uiState.value.delete?.error)
        sync.next = DeleteResult.Failed(SyncProblem(SyncProblemKind.SIN_SERVIDOR, "No se pudo conectar con el servidor NoLoBotes."))
        vm.confirmDelete(); advanceUntilIdle()
        assertEquals("No se pudo conectar con el servidor NoLoBotes.", vm.uiState.value.delete?.error)
        sync.next = DeleteResult.Deleted("Leche", 200)
        vm.confirmDelete(); advanceUntilIdle()
        assertNull(vm.uiState.value.delete)
        assertEquals("«Leche» se eliminó del servidor (DELETE 200) y del teléfono.", vm.uiState.value.message)
        assertEquals(listOf("1", "1", "1"), sync.deleted)
    }

    private class FakeInventory(initial: List<Food>) : InventoryRepository {
        val foods = MutableStateFlow(initial)
        val retired = mutableListOf<Triple<String, Outcome, Double>>()
        override fun observeFoods(): Flow<List<Food>> = foods
        override fun observeHistory(): Flow<List<Movement>> = flowOf(emptyList())
        override suspend fun getFood(id: String) = foods.value.firstOrNull { it.id == id }
        override suspend fun saveFood(food: Food, isNew: Boolean) = Unit
        override suspend fun retireFood(id: String, outcome: Outcome, quantity: Double) { retired += Triple(id, outcome, quantity) }
    }
    private class FakeSettings : SettingsRepository {
        override val settings = MutableStateFlow(AppSettings())
        override suspend fun setDarkTheme(enabled: Boolean) = Unit
        override suspend fun setSort(sort: InventorySort) = Unit
        override suspend fun setWelcomeTip(visible: Boolean) = Unit
        override suspend fun setNotifications(enabled: Boolean) = Unit
        override suspend fun setAlert48h(enabled: Boolean) = Unit
        override suspend fun setAlert24h(enabled: Boolean) = Unit
        override suspend fun setOnboardingCompleted(done: Boolean) = Unit
        override suspend fun setLocationConsent(granted: Boolean) = Unit
    }
    private class FakeSync : SyncRepository {
        override val status = MutableStateFlow(SyncStatus())
        var requests = 0
        var next: DeleteResult = DeleteResult.Deleted("", 200)
        val deleted = mutableListOf<String>()
        override fun requestSync() { requests++ }
        override suspend fun syncNow() = SyncReport(at = 0)
        override suspend fun deleteFood(id: String): DeleteResult { deleted += id; return next }
        override suspend fun checkServer(probe: ServerProbe) = ServiceCheck("GET", "estado", 200, 1, "OK")
        override suspend fun clearLocalData() = Unit
    }
}
