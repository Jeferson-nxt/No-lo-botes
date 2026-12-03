package com.nolobotes.viewmodel

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*

/**
 * Pantalla Cerca: puntos donde donar lo que no se va a consumir, ordenados por distancia.
 *
 * [origin] es la única copia de la ubicación del usuario y vive solo en memoria: al cerrar la app desaparece
 * y nunca se guarda ni se envía (RNF-16). Al retirar el consentimiento se borra en el acto.
 */
data class NearbyUiState(
    val points: List<NearbyPoint> = emptyList(),
    val radius: SearchRadius = SearchRadius.CINCO,
    val kinds: Set<DonationKind> = emptySet(),
    val query: String = "",
    val consent: Boolean = false,
    /** Ubicación en memoria; null si no hay consentimiento, permiso o señal. */
    val origin: GeoPoint? = null,
    val accuracyMeters: Float? = null,
    val loading: Boolean = true,
    val locating: Boolean = false,
    /** Android todavía no concedió el permiso y hay que pedírselo desde la pantalla. */
    val needsPermission: Boolean = false,
    val notice: String? = null,
    val error: String? = null,
    /** Nada cabía en el radio: [points] trae los más cercanos fuera de él, para no dejar la pantalla vacía. */
    val outsideRadius: Boolean = false
) {
    val total get() = points.size
    val hiddenByRadius get() = origin != null && radius.meters != null
}

class NearbyViewModel(
    private val repository: DonationPointRepository,
    private val settings: SettingsRepository,
    private val location: LocationProvider
) : ViewModel() {
    private val state = MutableStateFlow(NearbyUiState())
    val uiState = state.asStateFlow()
    private var catalog: List<DonationPoint> = emptyList()
    private var observer: Job? = null
    private var locating: Job? = null
    private var askedThisSession = false

    init { retry() }

    fun retry() {
        observer?.cancel()
        state.update { it.copy(loading = true, error = null) }
        observer = viewModelScope.launch {
            try {
                catalog = repository.points()
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                state.update { it.copy(loading = false, error = "No se pudieron cargar los puntos de donación.") }
                return@launch
            }
            settings.settings.map { it.locationConsent }.distinctUntilChanged().catch { e ->
                if (e is CancellationException) throw e
                state.update { it.copy(loading = false, error = "No se pudieron leer los ajustes.") }
            }.collect { consent ->
                if (!consent) {
                    // Retirar el consentimiento borra la ubicación guardada en memoria, sin esperar a cerrar la app.
                    state.update { it.copy(consent = false, origin = null, accuracyMeters = null,
                        needsPermission = false, loading = false, error = null).recompute() }
                    askedThisSession = false
                } else {
                    state.update { it.copy(consent = true, loading = false, error = null).recompute() }
                    if (!askedThisSession) { askedThisSession = true; locate() }
                }
            }
        }
    }

    /** Pide la ubicación. No hace nada sin consentimiento guardado (RN-22). */
    fun locate() {
        if (!NearbyRules.mayRequestLocation(state.value.consent)) return
        if (locating?.isActive == true) return
        if (!location.hasPermission()) {
            state.update { it.copy(needsPermission = true, locating = false) }
            return
        }
        state.update { it.copy(locating = true, needsPermission = false, notice = null) }
        locating = viewModelScope.launch {
            when (val result = location.current()) {
                is LocationResult.Available -> state.update {
                    it.copy(origin = result.point, accuracyMeters = result.accuracyMeters,
                        locating = false, needsPermission = false).recompute()
                }
                LocationResult.PermissionMissing -> state.update {
                    it.copy(locating = false, needsPermission = true, origin = null, accuracyMeters = null).recompute()
                }
                LocationResult.ServiceOff -> state.update {
                    it.copy(locating = false, origin = null, accuracyMeters = null,
                        notice = "La ubicación del teléfono está apagada. Actívala para ver las distancias.").recompute()
                }
                is LocationResult.Unavailable -> state.update {
                    it.copy(locating = false, notice = result.message).recompute()
                }
            }
        }
    }

    /** El usuario aceptó el aviso de privacidad: se guarda y recién entonces se pide el permiso de Android. */
    fun acceptLocation() { setConsent(true) }
    fun declineLocation() { setConsent(false) }
    private fun setConsent(granted: Boolean) {
        viewModelScope.launch {
            try { settings.setLocationConsent(granted) } catch (_: Exception) {
                state.update { it.copy(error = "No se pudo guardar la preferencia de ubicación.") }
            }
        }
    }
    /** Respuesta del diálogo del sistema. Si se niega, la pantalla sigue útil: catálogo sin distancias. */
    fun permissionResult(granted: Boolean) {
        if (granted) { state.update { it.copy(needsPermission = false) }; locate() }
        else state.update { it.copy(needsPermission = true, origin = null, accuracyMeters = null,
            notice = "Sin permiso de ubicación se muestran todos los puntos, sin distancias.").recompute() }
    }

    fun setRadius(radius: SearchRadius) = state.update { it.copy(radius = radius).recompute() }
    fun toggleKind(kind: DonationKind) = state.update {
        it.copy(kinds = if (kind in it.kinds) it.kinds - kind else it.kinds + kind).recompute()
    }
    fun search(query: String) = state.update { it.copy(query = query).recompute() }
    fun noticeShown() = state.update { it.copy(notice = null) }

    private fun NearbyUiState.recompute(): NearbyUiState {
        val inRadius = NearbyRules.build(catalog, origin, radius, kinds, query)
        if (inRadius.isNotEmpty() || origin == null || radius.meters == null) return copy(points = inRadius, outsideRadius = false)
        val nearest = NearbyRules.build(catalog, origin, SearchRadius.TODOS, kinds, query).take(NEAREST_OUTSIDE_RADIUS)
        return copy(points = nearest, outsideRadius = nearest.isNotEmpty())
    }

    private companion object { const val NEAREST_OUTSIDE_RADIUS = 5 }
}
