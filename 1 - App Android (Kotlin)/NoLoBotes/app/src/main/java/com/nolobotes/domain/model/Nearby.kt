package com.nolobotes.domain.model

import kotlin.math.*

/** Un punto en el mapa. Solo coordenadas: nunca se guarda ni se envía con un nombre de persona. */
data class GeoPoint(val latitude: Double, val longitude: Double) {
    init {
        require(latitude in -90.0..90.0) { "Latitud fuera de rango: $latitude" }
        require(longitude in -180.0..180.0) { "Longitud fuera de rango: $longitude" }
    }
}

/** Distancias sobre la Tierra. Haversine: error menor al 0,5 % y suficiente para "qué queda más cerca". */
object Geo {
    private const val EARTH_RADIUS_METERS = 6_371_008.8
    fun distanceMeters(from: GeoPoint, to: GeoPoint): Double {
        val dLat = Math.toRadians(to.latitude - from.latitude)
        val dLon = Math.toRadians(to.longitude - from.longitude)
        val lat1 = Math.toRadians(from.latitude)
        val lat2 = Math.toRadians(to.latitude)
        val a = sin(dLat / 2).pow(2) + cos(lat1) * cos(lat2) * sin(dLon / 2).pow(2)
        return 2 * EARTH_RADIUS_METERS * asin(min(1.0, sqrt(a)))
    }
    /** Texto corto para la lista: metros exactos muy cerca, redondeados a 10 hasta 1 km, un decimal hasta 100 km y enteros arriba. */
    fun formatDistance(meters: Double): String = when {
        meters < 100 -> "${meters.roundToInt()} m"
        meters < 1_000 -> "${(meters / 10).roundToInt() * 10} m"
        meters < 100_000 -> String.format(java.util.Locale.US, "%.1f km", meters / 1_000)
        else -> String.format(java.util.Locale.US, "%,d km", (meters / 1_000).roundToInt())
    }
}

enum class DonationKind(val label: String) {
    BANCO("Banco de alimentos"), COMEDOR("Comedor popular"), PARROQUIA("Parroquia"),
    MERCADO("Mercado"), COMPOSTAJE("Compostaje"), ACOPIO("Punto de acopio")
}

/**
 * Un lugar donde dejar alimentos que no se van a consumir, en vez de botarlos (destino "Regalado / donado").
 * [verified] distingue el catálogo de demostración del dato confirmado por el equipo: lo no verificado se
 * muestra como referencia, nunca como un horario garantizado.
 */
data class DonationPoint(
    val id: String, val name: String, val kind: DonationKind, val address: String, val district: String,
    val schedule: String, val accepts: List<String>, val position: GeoPoint, val verified: Boolean = false
)

/** Un punto del catálogo con su distancia a la ubicación del usuario; null si no hay ubicación. */
data class NearbyPoint(val point: DonationPoint, val distanceMeters: Double?) {
    val distanceLabel: String? get() = distanceMeters?.let { Geo.formatDistance(it) }
}

enum class SearchRadius(val label: String, val meters: Int?) {
    DOS("2 km", 2_000), CINCO("5 km", 5_000), DIEZ("10 km", 10_000), TODOS("Todos", null)
}

/** Resultado de pedir la ubicación. Cada caso tiene su mensaje en pantalla: nada falla en silencio. */
sealed interface LocationResult {
    data class Available(val point: GeoPoint, val accuracyMeters: Float?, val at: Long) : LocationResult
    /** El usuario no concedió el permiso de Android (o lo revocó). */
    data object PermissionMissing : LocationResult
    /** El permiso está, pero la ubicación del teléfono está apagada. */
    data object ServiceOff : LocationResult
    /** Hay permiso y servicio, pero no se obtuvo una posición (sin señal, tiempo agotado, error). */
    data class Unavailable(val message: String) : LocationResult
}

/** Filtros, distancias y orden de la pantalla Cerca. Reglas puras: se prueban sin Android. */
object NearbyRules {
    /**
     * RN-22: sin consentimiento guardado no se le pide la ubicación a Android.
     * El permiso del sistema se solicita solo después de que el usuario aceptó el aviso de privacidad.
     */
    fun mayRequestLocation(consent: Boolean) = consent

    fun build(points: List<DonationPoint>, origin: GeoPoint?, radius: SearchRadius = SearchRadius.TODOS,
        kinds: Set<DonationKind> = emptySet(), query: String = ""): List<NearbyPoint> {
        val needle = query.trim().lowercase()
        return points.asSequence()
            .filter { kinds.isEmpty() || it.kind in kinds }
            .filter { point ->
                needle.isEmpty() || point.name.lowercase().contains(needle) ||
                    point.district.lowercase().contains(needle) ||
                    point.accepts.any { it.lowercase().contains(needle) }
            }
            .map { NearbyPoint(it, origin?.let { from -> Geo.distanceMeters(from, it.position) }) }
            // El radio solo se aplica cuando hay desde dónde medir; sin ubicación se muestra el catálogo completo.
            .filter { near -> radius.meters == null || near.distanceMeters == null || near.distanceMeters <= radius.meters }
            .sortedWith(compareBy({ it.distanceMeters ?: Double.MAX_VALUE }, { it.point.name }))
            .toList()
    }
}
