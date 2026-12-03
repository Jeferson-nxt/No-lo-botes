package com.nolobotes

import android.content.Context
import androidx.room.Room
import com.nolobotes.data.alerts.WorkManagerAlertScheduler
import com.nolobotes.data.firebase.FirebaseAuthSignIn
import com.nolobotes.data.local.NoLoBotesDatabase
import com.nolobotes.data.location.PlayServicesLocationProvider
import com.nolobotes.data.local.RoomRecipeCache
import com.nolobotes.data.local.datastore.SessionStore
import com.nolobotes.data.local.datastore.sessionDataStore
import com.nolobotes.data.local.datastore.settingsDataStore
import com.nolobotes.data.local.preferences.LegacyTipPreferences
import com.nolobotes.data.network.AndroidConnectivityObserver
import com.nolobotes.data.remote.RetrofitClient
import com.nolobotes.data.remote.ServerAddress
import com.nolobotes.data.repository.*
import com.nolobotes.data.sync.WorkManagerSyncScheduler
import com.nolobotes.domain.repository.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.first

/** Inyección manual: dependencias únicas y contratos intercambiables para pruebas. */
class AppContainer(context: Context) {
    private val app = context.applicationContext
    // Vive lo que la app: una sincronización no se cancela al salir de una pantalla.
    private val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val database = Room.databaseBuilder(app, NoLoBotesDatabase::class.java, "nolobotes.db")
        .addCallback(NoLoBotesDatabase.seedCallback)
        .addMigrations(NoLoBotesDatabase.MIGRATION_1_2, NoLoBotesDatabase.MIGRATION_2_3, NoLoBotesDatabase.MIGRATION_3_4)
        .build()
    private val sessionStore = SessionStore(app.sessionDataStore)
    private val serverApi by lazy { RetrofitClient.server(ServerAddress.resolve(BuildConfig.SERVER_BASE_URL), sessionStore) }
    val inventoryRepository: InventoryRepository = OfflineInventoryRepository(database) {
        sessionStore.session.first()?.activeProfile
    }
    val settingsRepository: SettingsRepository = LocalSettingsRepository(
        app.settingsDataStore, LegacyTipPreferences(app))
    val recipeRepository: RecipeRepository by lazy {
        MealDbRecipeRepository(RetrofitClient.mealDb(BuildConfig.RECIPES_BASE_URL), RoomRecipeCache(database))
    }
    val syncRepository: SyncRepository by lazy {
        ServerSyncRepository(database, serverApi, AndroidConnectivityObserver(app), WorkManagerSyncScheduler(app), appScope,
            hasSession = { sessionStore.session.first() != null })
    }
    val accountRepository: AccountRepository by lazy {
        ServerAccountRepository(sessionStore, serverApi, { syncRepository.clearLocalData() }, appScope,
            FirebaseAuthSignIn(app))
    }
    val alertScheduler: AlertScheduler = WorkManagerAlertScheduler(app)
    // Pantalla Cerca: el catálogo no depende de la red y la ubicación no se guarda en ningún repositorio.
    val donationPointRepository: DonationPointRepository = CatalogDonationPointRepository()
    val locationProvider: LocationProvider by lazy { PlayServicesLocationProvider(app) }
}
