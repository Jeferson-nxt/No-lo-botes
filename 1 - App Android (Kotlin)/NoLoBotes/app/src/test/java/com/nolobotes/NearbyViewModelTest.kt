package com.nolobotes

import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import com.nolobotes.viewmodel.NearbyViewModel
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.test.*
import org.junit.*
import org.junit.Assert.*

/**
 * Validación funcional del sprint de geolocalización sin emulador: el ViewModel decide cuándo se pide la
 * ubicación, qué pasa con cada respuesta de Android y qué se borra al retirar el consentimiento.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class NearbyViewModelTest {
    private val dispatcher = StandardTestDispatcher()
    private val plaza = GeoPoint(-8.1116, -79.0288)
    @Before fun setup() { Dispatchers.setMain(dispatcher) }
    @After fun cleanup() { Dispatchers.resetMain() }

    private val catalog = listOf(
        DonationPoint("cerca", "Mercado Central", DonationKind.MERCADO, "Jr. Ayacucho", "Trujillo",
            "6:00 - 20:00", listOf("Frutas"), GeoPoint(-8.1125, -79.0275)),
        DonationPoint("lejos", "Parroquia de Huanchaco", DonationKind.PARROQUIA, "Plaza", "Huanchaco",
            "9:00 - 12:00", listOf("Abarrotes"), GeoPoint(-8.0806, -79.1197)))

    private fun viewModel(settings: FakeSettings = FakeSettings(), location: FakeLocation = FakeLocation()) =
        NearbyViewModel(FakeCatalog(catalog), settings, location)

    @Test fun withoutConsentTheLocationIsNeverRequested() = runTest(dispatcher) {
        val location = FakeLocation()
        val vm = viewModel(location = location)
        runCurrent()
        assertEquals("No se le puede pedir la ubicación a Android sin consentimiento", 0, location.calls)
        assertFalse(location.permissionAsked)
        // La pantalla sirve igual: catálogo completo y sin distancias.
        assertEquals(2, vm.uiState.value.total)
        assertTrue(vm.uiState.value.points.all { it.distanceMeters == null })
        // Incluso si algo llama a locate() directamente, la regla se respeta.
        vm.locate(); runCurrent()
        assertEquals(0, location.calls)
    }

    @Test fun consentThenPermissionGivesDistancesSortedByProximity() = runTest(dispatcher) {
        val settings = FakeSettings()
        val location = FakeLocation(granted = true, result = LocationResult.Available(plaza, 25f, 1_000L))
        val vm = viewModel(settings, location)
        runCurrent()
        vm.acceptLocation(); advanceUntilIdle()
        assertTrue(settings.current.value.locationConsent)
        assertEquals(1, location.calls)
        val state = vm.uiState.value
        assertEquals(plaza, state.origin)
        assertEquals(25f, state.accuracyMeters)
        // El radio por defecto son 5 km: Huanchaco (11 km) queda fuera hasta que se amplíe.
        assertEquals(SearchRadius.CINCO, state.radius)
        assertEquals(listOf("cerca"), state.points.map { it.point.id })
        assertNotNull(state.points.first().distanceLabel)
        assertFalse(state.locating)
        vm.setRadius(SearchRadius.TODOS)
        assertEquals("Con todos, ordenados por cercanía", listOf("cerca", "lejos"),
            vm.uiState.value.points.map { it.point.id })
    }

    @Test fun radiusFiltersOnlyOnceThereIsALocation() = runTest(dispatcher) {
        val location = FakeLocation(granted = true, result = LocationResult.Available(plaza, null, 0L))
        val vm = viewModel(FakeSettings(consent = true), location)
        advanceUntilIdle()
        vm.setRadius(SearchRadius.DOS)
        assertEquals(listOf("cerca"), vm.uiState.value.points.map { it.point.id })
        vm.setRadius(SearchRadius.TODOS)
        assertEquals(2, vm.uiState.value.total)
    }

    @Test fun farFromEveryPointShowsTheNearestInsteadOfAnEmptyList() = runTest(dispatcher) {
        // El emulador de Android parte en California: ningún punto de Trujillo entra en 5 km.
        val california = GeoPoint(37.422, -122.084)
        val location = FakeLocation(granted = true, result = LocationResult.Available(california, 5f, 0L))
        val vm = viewModel(FakeSettings(consent = true), location)
        advanceUntilIdle()
        val state = vm.uiState.value
        assertTrue(state.outsideRadius)
        // Huanchaco queda más al oeste, así que desde California es el más cercano.
        assertEquals(listOf("lejos", "cerca"), state.points.map { it.point.id })
        // Cuando algo sí entra en el radio, vuelve el filtro normal.
        location.result = LocationResult.Available(plaza, 5f, 0L)
        vm.locate(); advanceUntilIdle()
        assertFalse(vm.uiState.value.outsideRadius)
        assertEquals(listOf("cerca"), vm.uiState.value.points.map { it.point.id })
    }

    @Test fun missingPermissionAsksInsteadOfFailing() = runTest(dispatcher) {
        val location = FakeLocation(granted = false)
        val vm = viewModel(FakeSettings(consent = true), location)
        advanceUntilIdle()
        assertTrue("La pantalla debe ofrecer el permiso", vm.uiState.value.needsPermission)
        assertEquals("No se consulta la ubicación sin permiso", 0, location.calls)
        // El usuario lo niega: la lista sigue completa y sin distancias, con un aviso.
        vm.permissionResult(granted = false)
        assertNull(vm.uiState.value.origin)
        assertEquals(2, vm.uiState.value.total)
        assertNotNull(vm.uiState.value.notice)
        // Lo concede: recién ahí se consulta.
        location.granted = true
        vm.permissionResult(granted = true); advanceUntilIdle()
        assertEquals(1, location.calls)
    }

    @Test fun locationTurnedOffOrUnavailableIsExplained() = runTest(dispatcher) {
        val off = FakeLocation(granted = true, result = LocationResult.ServiceOff)
        val vmOff = viewModel(FakeSettings(consent = true), off)
        advanceUntilIdle()
        assertTrue(vmOff.uiState.value.notice!!.contains("apagada"))
        assertNull(vmOff.uiState.value.origin)
        assertEquals("Sin ubicación se sigue viendo todo el catálogo", 2, vmOff.uiState.value.total)

        val lost = FakeLocation(granted = true, result = LocationResult.Unavailable("Sin señal."))
        val vmLost = viewModel(FakeSettings(consent = true), lost)
        advanceUntilIdle()
        assertEquals("Sin señal.", vmLost.uiState.value.notice)
        assertFalse(vmLost.uiState.value.locating)
    }

    @Test fun revokingConsentErasesTheLocationInMemory() = runTest(dispatcher) {
        val settings = FakeSettings(consent = true)
        val location = FakeLocation(granted = true, result = LocationResult.Available(plaza, 20f, 0L))
        val vm = viewModel(settings, location)
        advanceUntilIdle()
        assertEquals(plaza, vm.uiState.value.origin)
        vm.declineLocation(); advanceUntilIdle()
        val state = vm.uiState.value
        assertNull("Al retirar el permiso la ubicación se borra en el acto", state.origin)
        assertNull(state.accuracyMeters)
        assertFalse(state.consent)
        assertEquals(2, state.total)
    }

    @Test fun catalogErrorIsReportedAndRetryable() = runTest(dispatcher) {
        val repo = FakeCatalog(catalog, failFirst = true)
        val vm = NearbyViewModel(repo, FakeSettings(), FakeLocation())
        advanceUntilIdle()
        assertNotNull(vm.uiState.value.error)
        vm.retry(); advanceUntilIdle()
        assertNull(vm.uiState.value.error)
        assertEquals(2, vm.uiState.value.total)
    }

    private class FakeCatalog(private val points: List<DonationPoint>, private var failFirst: Boolean = false) :
        DonationPointRepository {
        override suspend fun points(): List<DonationPoint> {
            if (failFirst) { failFirst = false; throw IllegalStateException("catálogo ilegible") }
            return points
        }
    }
    private class FakeLocation(var granted: Boolean = false,
        var result: LocationResult = LocationResult.PermissionMissing) : LocationProvider {
        var calls = 0
        var permissionAsked = false
        override fun hasPermission(): Boolean { permissionAsked = true; return granted }
        override suspend fun current(): LocationResult { calls++; return result }
    }
    private class FakeSettings(consent: Boolean = false) : SettingsRepository {
        val current = MutableStateFlow(AppSettings(locationConsent = consent))
        override val settings: Flow<AppSettings> = current
        override suspend fun setDarkTheme(enabled: Boolean) = Unit
        override suspend fun setSort(sort: InventorySort) = Unit
        override suspend fun setWelcomeTip(visible: Boolean) = Unit
        override suspend fun setNotifications(enabled: Boolean) = Unit
        override suspend fun setAlert48h(enabled: Boolean) = Unit
        override suspend fun setAlert24h(enabled: Boolean) = Unit
        override suspend fun setOnboardingCompleted(done: Boolean) = Unit
        override suspend fun setLocationConsent(granted: Boolean) {
            current.value = current.value.copy(locationConsent = granted)
        }
    }
}
