package com.nolobotes.viewmodel

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.InventoryRepository
import com.nolobotes.domain.repository.SyncRepository
import com.nolobotes.domain.validation.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.util.UUID

data class FoodFormUiState(val input: FoodInput = FoodInput("", "", 1, "unidad", "Despensa",
    LocalDate.now().toString(), LocalDate.now().plusDays(3).toString()),
    val loading: Boolean = false, val saving: Boolean = false, val saved: Boolean = false,
    val editable: Boolean = true, val error: String? = null, val editing: Boolean = false)
class FoodFormViewModel(private val repository: InventoryRepository, private val sync: SyncRepository,
    private val handle: SavedStateHandle) : ViewModel() {
    private val foodId = handle.get<String>("foodId")?.takeIf { it.isNotBlank() }
    private val state = MutableStateFlow(FoodFormUiState(loading = foodId != null, editing = foodId != null))
    val uiState = state.asStateFlow()
    init { load() }
    fun load() {
        viewModelScope.launch {
            try {
                if (foodId != null) {
                    state.update { it.copy(loading = true, error = null) }
                    val food = checkNotNull(repository.getFood(foodId)) { "Alimento no encontrado." }
                    check(food.active) { "El alimento ya no está disponible." }
                    state.value = FoodFormUiState(input = FoodInput(food.name, food.quantity.toString(),
                        food.categoryId, food.unit, food.location, food.entryDate.toString(), food.expirationDate.toString()), editing = true)
                }
                // Conserva borrador ante recreación del proceso; nunca reemplaza valores editados por datos antiguos.
                state.update { it.copy(input = restore(it.input)) }
            } catch (e: CancellationException) { throw e
            } catch (_: Exception) {
                state.update { it.copy(loading = false, editable = false, error = "No se pudo abrir este alimento.") }
            }
        }
    }
    private fun restore(f: FoodInput) = FoodInput(handle["name"] ?: f.name, handle["quantity"] ?: f.quantity,
        handle["category"] ?: f.categoryId, handle["unit"] ?: f.unit, handle["location"] ?: f.location,
        handle["entry"] ?: f.entryDate, handle["expiry"] ?: f.expirationDate)
    fun change(input: FoodInput) {
        if (state.value.saving) return
        handle["name"] = input.name; handle["quantity"] = input.quantity; handle["category"] = input.categoryId
        handle["unit"] = input.unit; handle["location"] = input.location
        handle["entry"] = input.entryDate; handle["expiry"] = input.expirationDate
        state.update { it.copy(input = input, error = null) }
    }
    /** Atajo del formulario: vencimiento = ingreso + [days]. Si el ingreso no es válido, usa hoy. */
    fun expiresIn(days: Long) {
        val entry = runCatching { LocalDate.parse(state.value.input.entryDate) }.getOrElse { LocalDate.now() }
        change(state.value.input.copy(expirationDate = entry.plusDays(days).toString()))
    }
    fun save() {
        val current = state.value
        if (current.loading || current.saving || current.saved || !current.editable) return
        val validated = FoodValidator.validate(current.input)
        if (validated.isFailure) {
            state.update { it.copy(error = validated.exceptionOrNull()?.message) }; return
        }
        val value = validated.getOrThrow()
        state.update { it.copy(saving = true, error = null) }
        viewModelScope.launch {
            try {
                val f = current.input
                repository.saveFood(Food(foodId ?: UUID.randomUUID().toString(), f.categoryId,
                    value.name, value.quantity, f.unit, f.location, value.entry, value.expiration), foodId == null)
                state.update { it.copy(saving = false, saved = true) }
                // Guardado en Room: ya funciona sin red. Ahora se respalda en el servidor (POST si es nuevo, PUT si no).
                sync.requestSync()
            } catch (e: CancellationException) { throw e
            } catch (_: Exception) { state.update { it.copy(saving = false, error = "No se pudo guardar. Reintenta.") } }
        }
    }
}
