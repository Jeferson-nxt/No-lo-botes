package com.nolobotes

import com.nolobotes.data.local.DonationCatalog
import com.nolobotes.domain.model.*
import org.junit.Assert.*
import org.junit.Test

/** Reglas del sprint de geolocalización (0.4.0): distancias, radio, filtros, orden y consentimiento. */
class GeolocationRulesTest {
    // Plaza de Armas de Trujillo: origen de referencia para las distancias.
    private val plaza = GeoPoint(-8.1116, -79.0288)

    private fun point(id: String, name: String, kind: DonationKind, position: GeoPoint,
        district: String = "Trujillo", accepts: List<String> = listOf("Frutas")) =
        DonationPoint(id, name, kind, "Dirección $id", district, "Lun a vie", accepts, position)

    @Test fun haversineMatchesKnownDistances() {
        // Un grado de latitud son unos 111 km en cualquier meridiano.
        val oneDegree = Geo.distanceMeters(GeoPoint(0.0, 0.0), GeoPoint(1.0, 0.0))
        assertEquals(111_195.0, oneDegree, 500.0)
        // Trujillo (plaza) a Huanchaco: unos 11 km en línea recta.
        val huanchaco = Geo.distanceMeters(plaza, GeoPoint(-8.0806, -79.1197))
        assertEquals(11_000.0, huanchaco, 800.0)
        // El mismo punto no tiene distancia, y medir en un sentido o en el otro da lo mismo.
        assertEquals(0.0, Geo.distanceMeters(plaza, plaza), 0.0)
        assertEquals(huanchaco, Geo.distanceMeters(GeoPoint(-8.0806, -79.1197), plaza), 0.1)
    }

    @Test fun distanceLabelIsReadable() {
        assertEquals("4 m", Geo.formatDistance(4.0))
        assertEquals("120 m", Geo.formatDistance(123.0))
        assertEquals("1.2 km", Geo.formatDistance(1_234.0))
        assertEquals("11.0 km", Geo.formatDistance(11_000.0))
        // Muy lejos (el emulador parte en California) no tiene sentido mostrar decimales.
        assertEquals("6,745 km", Geo.formatDistance(6_745_200.0))
    }

    @Test(expected = IllegalArgumentException::class)
    fun latitudeOutOfRangeFails() { GeoPoint(-91.0, 0.0) }

    @Test(expected = IllegalArgumentException::class)
    fun longitudeOutOfRangeFails() { GeoPoint(0.0, 181.0) }

    @Test fun radiusKeepsOnlyPointsInside() {
        val near = point("cerca", "Mercado Central", DonationKind.MERCADO, GeoPoint(-8.1125, -79.0275))
        val far = point("lejos", "Parroquia de Huanchaco", DonationKind.PARROQUIA, GeoPoint(-8.0806, -79.1197),
            district = "Huanchaco")
        val all = listOf(near, far)
        assertEquals(listOf("cerca"),
            NearbyRules.build(all, plaza, SearchRadius.DOS).map { it.point.id })
        assertEquals(listOf("cerca", "lejos"),
            NearbyRules.build(all, plaza, SearchRadius.TODOS).map { it.point.id })
        // 11 km: entra con el radio de 10 km solo si se amplía.
        assertEquals(listOf("cerca"), NearbyRules.build(all, plaza, SearchRadius.DIEZ).map { it.point.id })
    }

    @Test fun withoutLocationShowsEverythingSortedByName() {
        val a = point("a", "Zeta", DonationKind.MERCADO, GeoPoint(-8.11, -79.02))
        val b = point("b", "Alfa", DonationKind.COMEDOR, GeoPoint(-9.00, -79.90))
        // Sin origen el radio no se aplica: no hay desde dónde medir.
        val result = NearbyRules.build(listOf(a, b), origin = null, radius = SearchRadius.DOS)
        assertEquals(listOf("Alfa", "Zeta"), result.map { it.point.name })
        assertTrue(result.all { it.distanceMeters == null && it.distanceLabel == null })
    }

    @Test fun withLocationSortsByDistance() {
        val lejos = point("lejos", "Alfa", DonationKind.MERCADO, GeoPoint(-8.1247, -79.0398))
        val cerca = point("cerca", "Zeta", DonationKind.MERCADO, GeoPoint(-8.1120, -79.0290))
        val result = NearbyRules.build(listOf(lejos, cerca), plaza)
        assertEquals(listOf("cerca", "lejos"), result.map { it.point.id })
        assertTrue(result[0].distanceMeters!! < result[1].distanceMeters!!)
        assertNotNull(result[0].distanceLabel)
    }

    @Test fun kindAndQueryFilterTogether() {
        val mercado = point("m", "Mercado Unión", DonationKind.MERCADO, GeoPoint(-8.1215, -79.0325))
        val comedor = point("c", "Comedor de Laredo", DonationKind.COMEDOR, GeoPoint(-8.0861, -78.9600),
            district = "Laredo", accepts = listOf("Abarrotes"))
        val all = listOf(mercado, comedor)
        assertEquals(listOf("c"), NearbyRules.build(all, plaza, kinds = setOf(DonationKind.COMEDOR)).map { it.point.id })
        // La búsqueda mira nombre, distrito y lo que recibe.
        assertEquals(listOf("c"), NearbyRules.build(all, plaza, query = "laredo").map { it.point.id })
        assertEquals(listOf("c"), NearbyRules.build(all, plaza, query = "abarrotes").map { it.point.id })
        assertEquals(listOf("m"), NearbyRules.build(all, plaza, query = "UNIÓN").map { it.point.id })
        assertTrue(NearbyRules.build(all, plaza, query = "pizzería").isEmpty())
        // Sin tipos marcados se muestran todos.
        assertEquals(2, NearbyRules.build(all, plaza, kinds = emptySet()).size)
    }

    @Test fun locationIsNeverRequestedWithoutConsent() {
        assertFalse(NearbyRules.mayRequestLocation(consent = false))
        assertTrue(NearbyRules.mayRequestLocation(consent = true))
    }

    @Test fun catalogIsUsableAndHonestAboutItsData() {
        val points = DonationCatalog.points
        assertTrue("El catálogo no puede estar vacío", points.size >= 10)
        assertEquals("Los id deben ser únicos", points.size, points.map { it.id }.toSet().size)
        points.forEach { p ->
            assertTrue("Nombre vacío en ${p.id}", p.name.isNotBlank())
            assertTrue("Dirección vacía en ${p.id}", p.address.isNotBlank())
            assertTrue("Sin alimentos aceptados en ${p.id}", p.accepts.isNotEmpty())
            // Todos los puntos están en La Libertad: evita una coordenada tecleada al revés.
            assertEquals("Latitud fuera de Trujillo en ${p.id}", -8.1, p.position.latitude, 0.5)
            assertEquals("Longitud fuera de Trujillo en ${p.id}", -79.0, p.position.longitude, 0.5)
            assertFalse("Mientras el equipo no confirme, verified debe ser false (${p.id})", p.verified)
        }
        // Cubre los tipos que ofrece el filtro: al menos mercado, comedor y uno de acopio.
        val kinds = points.map { it.kind }.toSet()
        assertTrue(kinds.containsAll(listOf(DonationKind.MERCADO, DonationKind.COMEDOR)))
    }
}
