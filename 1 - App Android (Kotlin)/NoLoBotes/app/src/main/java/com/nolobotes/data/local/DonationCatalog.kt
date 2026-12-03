package com.nolobotes.data.local

import com.nolobotes.domain.model.DonationKind
import com.nolobotes.domain.model.DonationPoint
import com.nolobotes.domain.model.GeoPoint

/**
 * Catálogo de puntos de donación de Trujillo (La Libertad) que viaja dentro de la app: la pantalla Cerca
 * funciona sin Internet, igual que el inventario (RNF-01).
 *
 * **Datos de referencia, sin confirmar.** Las coordenadas son de lugares públicos conocidos y los horarios son
 * aproximados; por eso todos llevan `verified = false` y la pantalla los muestra como referencia. Antes de
 * publicar la app el equipo debe llamar a cada institución, confirmar dirección y horario y marcar `verified = true`.
 */
object DonationCatalog {
    val points: List<DonationPoint> = listOf(
        DonationPoint("tp-hermelinda", "Mercado Mayorista La Hermelinda", DonationKind.MERCADO,
            "Av. Los Incas s/n", "El Porvenir", "Lun a dom, 5:00 – 18:00",
            listOf("Frutas", "Verduras", "Granos"), GeoPoint(-8.0862, -79.0097)),
        DonationPoint("tp-central", "Mercado Central de Trujillo", DonationKind.MERCADO,
            "Jr. Ayacucho con Jr. Gamarra", "Trujillo", "Lun a dom, 6:00 – 20:00",
            listOf("Frutas", "Verduras", "Abarrotes"), GeoPoint(-8.1125, -79.0275)),
        DonationPoint("tp-palermo", "Mercado Zonal Palermo", DonationKind.MERCADO,
            "Av. César Vallejo", "Trujillo", "Lun a dom, 6:00 – 19:00",
            listOf("Frutas", "Verduras"), GeoPoint(-8.1180, -79.0232)),
        DonationPoint("tp-union", "Mercado Unión", DonationKind.MERCADO,
            "Av. Perú", "Trujillo", "Lun a dom, 6:00 – 19:00",
            listOf("Frutas", "Verduras", "Abarrotes"), GeoPoint(-8.1215, -79.0325)),
        DonationPoint("tp-noria", "Mercado La Noria", DonationKind.MERCADO,
            "Av. América Sur", "Trujillo", "Lun a dom, 6:00 – 18:00",
            listOf("Frutas", "Verduras"), GeoPoint(-8.1247, -79.0398)),
        DonationPoint("tp-comedor-alto", "Comedor popular de Alto Trujillo", DonationKind.COMEDOR,
            "Sector Alto Trujillo", "El Porvenir", "Lun a sáb, 8:00 – 14:00",
            listOf("Abarrotes", "Granos", "Verduras"), GeoPoint(-8.0597, -78.9752)),
        DonationPoint("tp-comedor-florencia", "Comedor popular Florencia de Mora", DonationKind.COMEDOR,
            "Av. Gran Chimú", "Florencia de Mora", "Lun a sáb, 8:00 – 14:00",
            listOf("Abarrotes", "Granos"), GeoPoint(-8.0797, -79.0127)),
        DonationPoint("tp-comedor-laredo", "Comedor popular de Laredo", DonationKind.COMEDOR,
            "Plaza de Armas de Laredo", "Laredo", "Lun a vie, 8:00 – 13:00",
            listOf("Abarrotes", "Granos"), GeoPoint(-8.0861, -78.9600)),
        DonationPoint("tp-parroquia-huanchaco", "Parroquia de Huanchaco", DonationKind.PARROQUIA,
            "Plaza de Armas de Huanchaco", "Huanchaco", "Lun a sáb, 9:00 – 12:00",
            listOf("Abarrotes", "Granos", "Lácteos"), GeoPoint(-8.0806, -79.1197)),
        DonationPoint("tp-banco-libertad", "Banco de alimentos (recepción La Libertad)", DonationKind.BANCO,
            "Av. España", "Trujillo", "Lun a vie, 9:00 – 17:00",
            listOf("Abarrotes", "Granos", "Lácteos", "Frutas"), GeoPoint(-8.1090, -79.0310)),
        DonationPoint("tp-acopio-upn", "Punto de acopio UPN campus Trujillo", DonationKind.ACOPIO,
            "Av. El Ejército 920", "Trujillo", "Lun a vie, 8:00 – 20:00",
            listOf("Abarrotes", "Granos"), GeoPoint(-8.1069, -79.0383)),
        DonationPoint("tp-compostaje-larco", "Compostaje municipal de Víctor Larco", DonationKind.COMPOSTAJE,
            "Av. Fátima", "Víctor Larco Herrera", "Lun a sáb, 7:00 – 15:00",
            listOf("Cáscaras", "Restos vegetales"), GeoPoint(-8.1386, -79.0486))
    )
}
