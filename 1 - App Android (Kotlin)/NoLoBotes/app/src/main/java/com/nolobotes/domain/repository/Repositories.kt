package com.nolobotes.domain.repository

import com.nolobotes.domain.model.*
import kotlinx.coroutines.flow.Flow

interface InventoryRepository {
    fun observeFoods(): Flow<List<Food>>
    fun observeHistory(): Flow<List<Movement>>
    suspend fun getFood(id: String): Food?
    suspend fun saveFood(food: Food, isNew: Boolean)
    /** Retira [quantity]; si cubre todo lo disponible el alimento sale del inventario. */
    suspend fun retireFood(id: String, outcome: Outcome, quantity: Double)
}
interface SettingsRepository {
    val settings: Flow<AppSettings>
    suspend fun setDarkTheme(enabled: Boolean)
    suspend fun setSort(sort: InventorySort)
    suspend fun setWelcomeTip(visible: Boolean)
    suspend fun setNotifications(enabled: Boolean)
    suspend fun setAlert48h(enabled: Boolean)
    suspend fun setAlert24h(enabled: Boolean)
    suspend fun setOnboardingCompleted(done: Boolean)
    suspend fun setLocationConsent(granted: Boolean)
}
/** Planificación de avisos. La implementación usa WorkManager; las pruebas, un doble. */
interface AlertScheduler {
    fun enableDaily()
    fun disable()
    fun runNow()
}
/** Puntos de donación de la pantalla Cerca. Hoy salen del catálogo local; mañana podrían venir del servidor. */
interface DonationPointRepository {
    suspend fun points(): List<DonationPoint>
}
/**
 * Ubicación del teléfono. La implementación usa Google Play Services; las pruebas, un doble.
 * Quien lo llama ya debe haber comprobado el consentimiento (RN-22): este contrato no decide por el usuario.
 */
interface LocationProvider {
    /** Si Android tiene concedido ACCESS_COARSE_LOCATION o ACCESS_FINE_LOCATION en este momento. */
    fun hasPermission(): Boolean
    suspend fun current(): LocationResult
}
