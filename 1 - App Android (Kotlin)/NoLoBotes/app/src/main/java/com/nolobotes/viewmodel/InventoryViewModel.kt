package com.nolobotes.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import com.nolobotes.domain.validation.ConsumptionRule
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import java.time.LocalDate

data class FoodUiModel(val food: Food, val status: ExpirationStatus)
data class InventorySummary(val total: Int = 0, val expired: Int = 0, val urgent: Int = 0)
/** Diálogo de retiro: el usuario elige destino y cuánto sale (todo o una parte). */
data class RetireDialogState(val foodId: String, val foodName: String, val unit: String, val available: Double,
    val quantity: String, val outcome: Outcome = Outcome.CONSUMIDO, val error: String? = null)
/** Confirmación antes de eliminar (DELETE). [error]: lo que respondió el servidor o la regla que lo impidió. */
data class DeleteDialogState(val foodId: String, val foodName: String, val error: String? = null)
data class InventoryUiState(
    val foods: List<FoodUiModel> = emptyList(), val summary: InventorySummary = InventorySummary(),
    val query: String = "", val onlyUrgent: Boolean = false, val location: String? = null,
    val loading: Boolean = true, val error: String? = null, val busy: Boolean = false,
    val retire: RetireDialogState? = null, val delete: DeleteDialogState? = null, val message: String? = null,
    val server: ServerUiState = ServerUiState.Unknown
) { val filtering get() = query.isNotBlank() || onlyUrgent || location != null }

class InventoryViewModel(private val repository: InventoryRepository,
    private val settings: SettingsRepository,
    private val sync: SyncRepository,
    private val today: Flow<LocalDate> = flow { while (true) { emit(LocalDate.now()); delay(30_000) } }
) : ViewModel() {
    private data class Filters(val query: String = "", val onlyUrgent: Boolean = false, val location: String? = null)
    private data class Extras(val error: String? = null, val busy: Boolean = false,
        val retire: RetireDialogState? = null, val delete: DeleteDialogState? = null, val message: String? = null)
    private val filters = MutableStateFlow(Filters())
    private val extras = MutableStateFlow(Extras())
    private val state = MutableStateFlow(InventoryUiState())
    val uiState = state.asStateFlow()
    private var observer: Job? = null
    init {
        retry()
        observeServerMessages()
        // Read (GET): al abrir el inventario se consulta el servidor y se suben los cambios pendientes.
        sync.requestSync()
    }

    fun retry() {
        observer?.cancel()
        state.update { it.copy(loading = true, error = null) }
        extras.update { it.copy(error = null) }
        observer = viewModelScope.launch {
            // Recalcula al reabrir y durante uso prolongado, incluso si no cambia Room.
            combine(repository.observeFoods(), settings.settings, filters, today) { foods, prefs, f, date ->
                val rows = foods.map { FoodUiModel(it, it.expirationStatus(date)) }
                val summary = InventorySummary(rows.size, rows.count { it.status == ExpirationStatus.EXPIRED },
                    rows.count { it.status.isUrgent })
                val visible = rows.filter { row ->
                    row.food.name.contains(f.query.trim(), ignoreCase = true) &&
                        (!f.onlyUrgent || row.status.isUrgent) && (f.location == null || row.food.location == f.location)
                }
                val sorted = when (prefs.sort) {
                    InventorySort.EXPIRATION -> visible.sortedWith(compareBy<FoodUiModel> { it.food.expirationDate }.thenBy { it.food.name })
                    InventorySort.NAME -> visible.sortedBy { it.food.name.lowercase() }
                }
                InventoryUiState(sorted, summary, f.query, f.onlyUrgent, f.location, loading = false)
            }.combine(extras) { value, e ->
                value.copy(error = e.error, busy = e.busy, retire = e.retire, delete = e.delete, message = e.message)
            }.combine(sync.status) { value, status ->
                value.copy(server = ServerUiState.from(status, value.summary.total))
            }.catch { e ->
                if (e is CancellationException) throw e
                emit(InventoryUiState(query = filters.value.query, loading = false,
                    error = "No se pudo cargar el inventario. Reintenta."))
            }.collect { state.value = it }
        }
    }

    /** Cada sincronización que cambió algo deja un mensaje con lo que confirmó el servidor (método y código). */
    private fun observeServerMessages() {
        val previous = sync.status.value.lastReport?.at
        viewModelScope.launch {
            sync.status.mapNotNull { it.lastReport }.filter { it.at != previous }.distinctUntilChangedBy { it.at }
                .collect { report -> SyncMessages.summary(report)?.let { text -> extras.update { it.copy(message = text) } } }
        }
    }

    fun search(value: String) = filters.update { it.copy(query = value) }
    fun toggleUrgent() = filters.update { it.copy(onlyUrgent = !it.onlyUrgent) }
    fun selectLocation(location: String?) = filters.update { it.copy(location = if (it.location == location) null else location) }
    /** Botón Sincronizar, Reintentar o deslizar hacia abajo. Si ya hay una en curso, no se duplica. */
    fun syncNow() { if (!sync.status.value.syncing) sync.requestSync() }

    fun openRetire(id: String) {
        val food = state.value.foods.firstOrNull { it.food.id == id }?.food ?: return
        extras.update { it.copy(retire = RetireDialogState(food.id, food.name, food.unit, food.quantity,
            formatQuantity(food.quantity))) }
    }
    fun changeRetire(quantity: String? = null, outcome: Outcome? = null) = extras.update { e ->
        e.copy(retire = e.retire?.let { r -> r.copy(quantity = quantity ?: r.quantity, outcome = outcome ?: r.outcome, error = null) })
    }
    fun dismissRetire() { if (!extras.value.busy) extras.update { it.copy(retire = null) } }
    fun confirmRetire() {
        val dialog = extras.value.retire ?: return
        if (extras.value.busy) return
        val quantity = ConsumptionRule.parse(dialog.quantity, dialog.available).getOrElse { e ->
            extras.update { it.copy(retire = dialog.copy(error = e.message)) }; return
        }
        extras.update { it.copy(busy = true) }
        viewModelScope.launch {
            try {
                repository.retireFood(dialog.foodId, dialog.outcome, quantity)
                val partial = quantity < dialog.available
                extras.update { it.copy(retire = null, error = null, message = if (partial)
                    "${formatQuantity(quantity)} ${dialog.unit} de ${dialog.foodName}: ${dialog.outcome.label.lowercase()}"
                    else "${dialog.foodName} salió del inventario: ${dialog.outcome.label.lowercase()}") }
                sync.requestSync()   // PUT del alimento y POST del retiro
            } catch (e: CancellationException) { throw e
            } catch (_: Exception) {
                extras.update { it.copy(retire = dialog.copy(error = "No se pudo registrar el retiro. Reintenta.")) }
            } finally { extras.update { it.copy(busy = false) } }
        }
    }

    fun askDelete(id: String) {
        val food = state.value.foods.firstOrNull { it.food.id == id }?.food ?: return
        extras.update { it.copy(delete = DeleteDialogState(food.id, food.name)) }
    }
    fun dismissDelete() { if (!extras.value.busy) extras.update { it.copy(delete = null) } }
    fun confirmDelete() {
        val dialog = extras.value.delete ?: return
        if (extras.value.busy) return
        extras.update { it.copy(busy = true, delete = dialog.copy(error = null)) }
        viewModelScope.launch {
            try {
                when (val result = sync.deleteFood(dialog.foodId)) {
                    is DeleteResult.Deleted -> extras.update { it.copy(delete = null, message = deletedMessage(result)) }
                    is DeleteResult.Blocked -> extras.update { it.copy(delete = dialog.copy(error = result.message)) }
                    is DeleteResult.Failed -> extras.update { it.copy(delete = dialog.copy(error = result.problem.message)) }
                }
            } catch (e: CancellationException) { throw e
            } catch (_: Exception) {
                extras.update { it.copy(delete = dialog.copy(error = "No se pudo eliminar. Reintenta.")) }
            } finally { extras.update { it.copy(busy = false) } }
        }
    }
    private fun deletedMessage(result: DeleteResult.Deleted) = when (result.httpCode) {
        null -> "«${result.name}» se eliminó del teléfono (aún no estaba en el servidor)."
        404 -> "«${result.name}» ya no estaba en el servidor (404); se quitó del teléfono."
        else -> "«${result.name}» se eliminó del servidor (DELETE ${result.httpCode}) y del teléfono."
    }
    fun messageShown() = extras.update { it.copy(message = null) }
}
