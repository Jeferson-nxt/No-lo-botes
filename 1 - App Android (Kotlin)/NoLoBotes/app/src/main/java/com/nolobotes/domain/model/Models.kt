package com.nolobotes.domain.model

import java.time.LocalDate

data class Category(val id: Int, val name: String)
object Catalog {
    val categories = listOf(Category(1, "Frutas"), Category(2, "Verduras"), Category(3, "Lácteos"),
        Category(4, "Carnes"), Category(5, "Granos"), Category(6, "Otros"))
    val units = listOf("unidad", "kg", "g", "L", "ml")
    val locations = listOf("Despensa", "Refrigerador", "Congelador")
}
data class Food(
    val id: String, val categoryId: Int, val name: String, val quantity: Double,
    val unit: String, val location: String, val entryDate: LocalDate,
    val expirationDate: LocalDate, val active: Boolean = true,
    /** Si el servidor ya tiene este alimento tal como está en el teléfono. */
    val syncState: SyncState = SyncState.LOCAL,
    /** Integrante que lo registró. Null en lo anterior a las cuentas familiares. */
    val registeredById: String? = null, val registeredBy: String? = null
)
enum class Outcome(val label: String, val saved: Boolean) {
    CONSUMIDO("Consumido", true), USADO("Usado en receta", true),
    REGALADO("Regalado / donado", true), DESPERDICIADO("Desperdiciado", false)
}
data class Movement(val id: String, val foodId: String, val foodName: String,
    val quantity: Double, val unit: String, val outcome: Outcome, val timestamp: Long,
    /** Integrante que hizo el retiro. Null en lo anterior a las cuentas familiares. */
    val profile: String? = null)
enum class InventorySort { EXPIRATION, NAME }
data class AppSettings(
    val darkTheme: Boolean = false,
    val sort: InventorySort = InventorySort.EXPIRATION,
    val showWelcomeTip: Boolean = true,
    val notificationsEnabled: Boolean = true,
    val alert48h: Boolean = true,
    val alert24h: Boolean = true,
    val onboardingCompleted: Boolean = false,
    /** RN-22: el usuario aceptó el aviso de privacidad de la pantalla Cerca. Sin esto no se pide la ubicación. */
    val locationConsent: Boolean = false
)
enum class ExpirationStatus(val label: String) {
    EXPIRED("Fecha vencida"), TODAY("Vence hoy"), SOON("Vence pronto"), OK("Con tiempo")
}
fun Food.expirationStatus(today: LocalDate): ExpirationStatus = when {
    expirationDate < today -> ExpirationStatus.EXPIRED
    expirationDate == today -> ExpirationStatus.TODAY
    expirationDate <= today.plusDays(2) -> ExpirationStatus.SOON
    else -> ExpirationStatus.OK
}
val ExpirationStatus.isUrgent get() = this != ExpirationStatus.OK

/** Cantidades sin ceros sobrantes: 2.0 → "2", 1.50 → "1.5". */
fun formatQuantity(value: Double): String =
    java.math.BigDecimal.valueOf(value).setScale(2, java.math.RoundingMode.HALF_UP).stripTrailingZeros().toPlainString()
