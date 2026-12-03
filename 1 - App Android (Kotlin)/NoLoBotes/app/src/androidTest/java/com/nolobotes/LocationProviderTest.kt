package com.nolobotes

import android.Manifest
import android.content.Context
import android.location.Location
import android.location.LocationManager
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.rule.GrantPermissionRule
import com.nolobotes.data.location.PlayServicesLocationProvider
import com.nolobotes.domain.model.Geo
import com.nolobotes.domain.model.GeoPoint
import com.nolobotes.domain.model.LocationResult
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Validación en dispositivo del proveedor de ubicación (RF-37). Usa un proveedor de prueba del sistema,
 * así que antes de correrla hay que permitir ubicaciones simuladas:
 *
 * `adb shell appops set com.nolobotes android:mock_location allow`
 *
 * La posición simulada es la Plaza de Armas de Trujillo; la prueba comprueba que llega al dominio como
 * [GeoPoint] y que la distancia calculada contra un punto del catálogo es la esperada.
 */
@RunWith(AndroidJUnit4::class)
class LocationProviderTest {
    @get:Rule val permissions: GrantPermissionRule = GrantPermissionRule.grant(
        Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)

    private val context: Context = ApplicationProvider.getApplicationContext()
    private val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private val plaza = GeoPoint(-8.1116, -79.0288)
    private var installed = false

    @Before fun addTestProvider() {
        // La reinstalación de cada corrida reinicia el permiso de ubicaciones simuladas: se concede aquí.
        allowMockLocation()
        manager.addTestProvider(LocationManager.GPS_PROVIDER, false, false, false, false,
            true, true, true, 1, 1)
        manager.setTestProviderEnabled(LocationManager.GPS_PROVIDER, true)
        installed = true
    }

    @After fun removeTestProvider() {
        if (installed) runCatching { manager.removeTestProvider(LocationManager.GPS_PROVIDER) }
    }

    @Test fun permissionGrantedIsSeenByTheProvider() {
        assertTrue(PlayServicesLocationProvider(context).hasPermission())
    }

    @Test fun aSimulatedPositionReachesTheDomainAsGeoPoint() = runBlocking {
        // Desde Android 10 solo una app en primer plano recibe la ubicación: se abre la pantalla real.
        ActivityScenario.launch(MainActivity::class.java).use {
        manager.setTestProviderLocation(LocationManager.GPS_PROVIDER, locationAt(plaza, accuracy = 20f))
        assertNotNull("El proveedor de prueba no guardó la posición simulada",
            manager.getLastKnownLocation(LocationManager.GPS_PROVIDER))
        // Tiempo corto: si el proveedor fusionado no responde, entra el respaldo del LocationManager.
        val result = PlayServicesLocationProvider(context, timeoutMillis = 3_000).current()
        assertTrue("Se esperaba una ubicación, llegó $result", result is LocationResult.Available)
        val available = result as LocationResult.Available
        assertEquals(plaza.latitude, available.point.latitude, 0.001)
        assertEquals(plaza.longitude, available.point.longitude, 0.001)
        // El Mercado Central está a unos 175 m de la plaza: la distancia se calcula sobre la posición recibida.
        val mercado = GeoPoint(-8.1125, -79.0275)
        assertEquals(175.0, Geo.distanceMeters(available.point, mercado), 25.0)
        }
    }

    /**
     * Permite ubicaciones simuladas para esta app. Cada corrida reinstala el APK y el permiso se pierde,
     * así que se concede desde la propia prueba. Hay que leer la salida del comando: `executeShellCommand`
     * devuelve enseguida y, sin vaciar el descriptor, la orden puede no haberse aplicado todavía.
     */
    private fun allowMockLocation() {
        shell("appops set ${context.packageName} android:mock_location allow")
        val state = shell("appops get ${context.packageName} android:mock_location")
        assertTrue("appops no concedió mock_location: $state", state.contains("allow"))
    }

    private fun shell(command: String): String {
        val descriptor = InstrumentationRegistry.getInstrumentation().uiAutomation.executeShellCommand(command)
        return ParcelFileDescriptor.AutoCloseInputStream(descriptor).use { it.readBytes().decodeToString() }
    }

    private fun locationAt(point: GeoPoint, accuracy: Float) =
        Location(LocationManager.GPS_PROVIDER).apply {
            latitude = point.latitude
            longitude = point.longitude
            this.accuracy = accuracy
            time = System.currentTimeMillis()
            elapsedRealtimeNanos = SystemClock.elapsedRealtimeNanos()
        }
}
