package com.nolobotes.data.repository

import com.nolobotes.data.local.DonationCatalog
import com.nolobotes.domain.model.DonationPoint
import com.nolobotes.domain.repository.DonationPointRepository

/**
 * Lee los puntos del catálogo que viene con la app. Es un contrato aparte para que, cuando el equipo
 * confirme los datos, la lista pueda venir del servidor NoLoBotes sin tocar el ViewModel ni la pantalla.
 */
class CatalogDonationPointRepository : DonationPointRepository {
    override suspend fun points(): List<DonationPoint> = DonationCatalog.points
}
