package com.nolobotes.data.repository

import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.*
import com.nolobotes.data.local.preferences.LegacyTipPreferences
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.SettingsRepository
import kotlinx.coroutines.flow.*

class LocalSettingsRepository(private val store: DataStore<Preferences>,
    private val legacy: LegacyTipPreferences) : SettingsRepository {
    private val tip = MutableStateFlow(legacy.isTipVisible())
    // Claves del informe (sección 7): avisos, orden e introducción. Ninguna guarda credenciales.
    private object Keys {
        val DARK = booleanPreferencesKey("dark_theme")
        val SORT = stringPreferencesKey("inventory_sort")
        val NOTIFICATIONS = booleanPreferencesKey("notifications_enabled")
        val ALERT_48H = booleanPreferencesKey("alert_48h")
        val ALERT_24H = booleanPreferencesKey("alert_24h")
        val ONBOARDING = booleanPreferencesKey("onboarding_completed")
        val LOCATION_CONSENT = booleanPreferencesKey("location_consent")
    }
    // Los errores se propagan al ViewModel: no fingir lectura exitosa ni sobrescribir datos corruptos.
    override val settings = combine(store.data, tip) { prefs, visible ->
        AppSettings(
            darkTheme = prefs[Keys.DARK] ?: false,
            sort = InventorySort.entries.firstOrNull { it.name == prefs[Keys.SORT] } ?: InventorySort.EXPIRATION,
            showWelcomeTip = visible,
            notificationsEnabled = prefs[Keys.NOTIFICATIONS] ?: true,
            alert48h = prefs[Keys.ALERT_48H] ?: true,
            alert24h = prefs[Keys.ALERT_24H] ?: true,
            onboardingCompleted = prefs[Keys.ONBOARDING] ?: false,
            // Por defecto false: la ubicación es siempre una decisión explícita del usuario.
            locationConsent = prefs[Keys.LOCATION_CONSENT] ?: false)
    }
    override suspend fun setDarkTheme(enabled: Boolean) { store.edit { it[Keys.DARK] = enabled } }
    override suspend fun setSort(sort: InventorySort) { store.edit { it[Keys.SORT] = sort.name } }
    override suspend fun setWelcomeTip(visible: Boolean) {
        legacy.setTipVisible(visible)
        tip.value = visible
    }
    override suspend fun setNotifications(enabled: Boolean) { store.edit { it[Keys.NOTIFICATIONS] = enabled } }
    override suspend fun setAlert48h(enabled: Boolean) { store.edit { it[Keys.ALERT_48H] = enabled } }
    override suspend fun setAlert24h(enabled: Boolean) { store.edit { it[Keys.ALERT_24H] = enabled } }
    override suspend fun setOnboardingCompleted(done: Boolean) { store.edit { it[Keys.ONBOARDING] = done } }
    override suspend fun setLocationConsent(granted: Boolean) { store.edit { it[Keys.LOCATION_CONSENT] = granted } }
}
