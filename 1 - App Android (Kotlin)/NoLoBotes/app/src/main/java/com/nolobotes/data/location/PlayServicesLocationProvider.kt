package com.nolobotes.data.location

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.android.gms.tasks.CancellationTokenSource
import com.google.android.gms.tasks.Task
import com.nolobotes.domain.model.GeoPoint
import com.nolobotes.domain.model.LocationResult
import com.nolobotes.domain.repository.LocationProvider
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume

/**
 * Ubicación con el proveedor fusionado de Google Play Services (RF-37).
 *
 * Privacidad: la posición se devuelve al ViewModel y vive en memoria mientras la pantalla está abierta.
 * No se escribe en Room, ni en DataStore, ni se envía al servidor NoLoBotes ni a TheMealDB (RNF-16).
 *
 * Se pide precisión equilibrada (PRIORITY_BALANCED_POWER_ACCURACY, ~100 m), que basta para ordenar
 * puntos de donación por cercanía y gasta menos batería y menos precisión personal que el GPS fino.
 *
 * Si Play Services no responde (teléfonos sin servicios de Google, emuladores, versión antigua) se
 * recurre a la última posición conocida del `LocationManager` de Android, que no depende de Google.
 */
class PlayServicesLocationProvider(context: Context,
    private val timeoutMillis: Long = 15_000) : LocationProvider {
    private val app = context.applicationContext
    private val client by lazy { LocationServices.getFusedLocationProviderClient(app) }
    private val manager get() = app.getSystemService(Context.LOCATION_SERVICE) as? LocationManager

    override fun hasPermission(): Boolean = PERMISSIONS.any {
        ContextCompat.checkSelfPermission(app, it) == PackageManager.PERMISSION_GRANTED
    }

    private fun servicesOn(): Boolean {
        val manager = manager ?: return false
        return if (Build.VERSION.SDK_INT >= 28) manager.isLocationEnabled
        else manager.isProviderEnabled(LocationManager.GPS_PROVIDER) ||
            manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
    }

    // El permiso se comprueba arriba; SuppressLint evita el aviso del analizador por la llamada indirecta.
    @SuppressLint("MissingPermission")
    override suspend fun current(): LocationResult {
        if (!hasPermission()) return LocationResult.PermissionMissing
        if (!servicesOn()) return LocationResult.ServiceOff
        val cancellation = CancellationTokenSource()
        val location = try {
            withTimeoutOrNull(timeoutMillis) {
                client.getCurrentLocation(Priority.PRIORITY_BALANCED_POWER_ACCURACY, cancellation.token).await()
                    ?: client.lastLocation.await()
            } ?: lastKnown()
        } catch (_: SecurityException) {
            // El permiso se revocó entre la comprobación y la llamada.
            return LocationResult.PermissionMissing
        } catch (e: Exception) {
            return LocationResult.Unavailable("No se pudo obtener la ubicación: ${e.message ?: "error desconocido"}.")
        } finally {
            cancellation.cancel()
        }
        return when {
            location == null -> LocationResult.Unavailable(
                "No se pudo obtener la ubicación. Sal a un lugar abierto o vuelve a intentarlo.")
            else -> LocationResult.Available(GeoPoint(location.latitude, location.longitude),
                if (location.hasAccuracy()) location.accuracy else null, location.time)
        }
    }

    /** Respaldo sin Google: la posición más reciente que guarde cualquier proveedor del sistema. */
    @SuppressLint("MissingPermission")
    private fun lastKnown(): Location? {
        val manager = manager ?: return null
        return listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER)
            .mapNotNull { provider ->
                runCatching { if (manager.isProviderEnabled(provider)) manager.getLastKnownLocation(provider) else null }
                    .getOrNull()
            }
            .maxByOrNull { it.time }
    }

    private suspend fun <T> Task<T>.await(): T? = suspendCancellableCoroutine { cont: CancellableContinuation<T?> ->
        addOnSuccessListener { if (cont.isActive) cont.resume(it) }
        addOnFailureListener { if (cont.isActive) cont.resume(null) }
        addOnCanceledListener { if (cont.isActive) cont.resume(null) }
    }

    companion object {
        val PERMISSIONS = arrayOf(Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION)
    }
}
