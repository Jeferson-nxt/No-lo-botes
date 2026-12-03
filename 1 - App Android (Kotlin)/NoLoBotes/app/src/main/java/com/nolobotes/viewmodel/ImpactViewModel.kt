package com.nolobotes.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.InventoryRepository
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import java.time.LocalDate
import java.time.ZoneId

/** Impacto (ODS 12.3) e historial: ambos salen de la tabla movimientos. */
data class ImpactUiState(val month: ImpactSummary = ImpactSummary(0, emptyMap()),
    val total: ImpactSummary = ImpactSummary(0, emptyMap()), val movements: List<Movement> = emptyList(),
    val loading: Boolean = true, val error: String? = null)
class ImpactViewModel(private val repository: InventoryRepository,
    private val zone: ZoneId = ZoneId.systemDefault()) : ViewModel() {
    private val state = MutableStateFlow(ImpactUiState())
    val uiState = state.asStateFlow()
    private var observer: Job? = null
    init { retry() }
    fun retry() {
        observer?.cancel()
        state.value = ImpactUiState()
        observer = viewModelScope.launch {
            repository.observeHistory().catch { e ->
                if (e is CancellationException) throw e
                state.value = ImpactUiState(loading = false, error = "No se pudo cargar el historial.")
            }.collect { movements ->
                val monthStart = LocalDate.now(zone).withDayOfMonth(1).atStartOfDay(zone).toInstant().toEpochMilli()
                state.value = ImpactUiState(ImpactSummary.of(movements, monthStart), ImpactSummary.of(movements),
                    movements, loading = false)
            }
        }
    }
}
