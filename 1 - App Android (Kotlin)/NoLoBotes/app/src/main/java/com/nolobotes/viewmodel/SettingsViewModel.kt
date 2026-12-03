package com.nolobotes.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*

data class SettingsUiState(val settings: AppSettings = AppSettings(), val loading: Boolean = true,
    val busy: Boolean = false, val error: String? = null,
    val checkingService: Boolean = false, val serviceCheck: ServiceCheck? = null, val message: String? = null,
    /** Prueba del servidor propio en curso (una a la vez) y su último resultado. */
    val checkingServer: ServerProbe? = null, val serverCheck: ServiceCheck? = null)
class SettingsViewModel(private val repository: SettingsRepository, private val scheduler: AlertScheduler,
    private val recipes: RecipeRepository? = null, private val server: SyncRepository? = null) : ViewModel() {
    private val state = MutableStateFlow(SettingsUiState())
    val uiState = state.asStateFlow()
    private var observer: Job? = null
    private var scheduled: Boolean? = null
    init { retry() }
    fun retry() {
        observer?.cancel()
        state.update { it.copy(loading = true, error = null) }
        observer = viewModelScope.launch {
            repository.settings.catch { e ->
                if (e is CancellationException) throw e
                state.update { it.copy(loading = false, error = "No se pudieron leer los ajustes.") }
            }.collect { prefs ->
                syncAlerts(prefs.notificationsEnabled)
                state.update { it.copy(settings = prefs, loading = false, error = null) }
            }
        }
    }
    /** Mantiene WorkManager alineado con la preferencia guardada en DataStore. */
    private fun syncAlerts(enabled: Boolean) {
        if (scheduled == enabled) return
        scheduled = enabled
        if (enabled) scheduler.enableDaily() else scheduler.disable()
    }
    private fun write(action: suspend () -> Unit) {
        if (state.value.loading || state.value.busy) return
        state.update { it.copy(busy = true) }
        viewModelScope.launch {
            try { action()
            } catch (e: CancellationException) { throw e
            } catch (_: Exception) { state.update { it.copy(error = "No se pudo guardar el ajuste.") }
            } finally { state.update { it.copy(busy = false) } }
        }
    }
    fun dark(enabled: Boolean) = write { repository.setDarkTheme(enabled) }
    fun sort(sort: InventorySort) = write { repository.setSort(sort) }
    fun tip(visible: Boolean) = write { repository.setWelcomeTip(visible) }
    fun notifications(enabled: Boolean) = write { repository.setNotifications(enabled) }
    fun alert48(enabled: Boolean) = write { repository.setAlert48h(enabled) }
    fun alert24(enabled: Boolean) = write { repository.setAlert24h(enabled) }
    /** [granted] null: se saltó la introducción y se conserva la preferencia de avisos. */
    fun finishOnboarding(granted: Boolean?) = write {
        if (granted != null) repository.setNotifications(granted)
        repository.setOnboardingCompleted(true)
    }
    /** Interruptor maestro de la pantalla Cerca (RN-22). Al apagarlo la app deja de pedir la ubicación. */
    fun locationConsent(granted: Boolean) = write { repository.setLocationConsent(granted) }
    fun restartOnboarding() = write { repository.setOnboardingCompleted(false) }
    fun testAlert() {
        scheduler.runNow()
        state.update { it.copy(message = "Aviso de prueba enviado. Revisa la barra de notificaciones.") }
    }
    fun permissionDenied() = state.update {
        it.copy(message = "Sin permiso no hay avisos. Puedes activarlo en Ajustes del sistema → Notificaciones.")
    }
    fun messageShown() = state.update { it.copy(message = null) }
    /** Una solicitud real al servidor NoLoBotes; las de error (404, 400, timeout) muestran cómo responde la app. */
    fun checkServer(probe: ServerProbe) {
        val api = server ?: return
        if (state.value.checkingServer != null) return
        state.update { it.copy(checkingServer = probe) }
        viewModelScope.launch {
            val result = api.checkServer(probe)
            state.update { it.copy(checkingServer = null, serverCheck = result) }
        }
    }
    fun checkService() {
        val api = recipes ?: return
        if (state.value.checkingService) return
        state.update { it.copy(checkingService = true) }
        viewModelScope.launch {
            val result = api.checkService()
            state.update { it.copy(checkingService = false, serviceCheck = result) }
        }
    }
}
