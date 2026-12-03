package com.nolobotes.domain.model

import java.time.LocalDate

/** Qué avisar hoy según las preferencias de 48 h / 24 h. Regla pura: se prueba sin Android. */
data class AlertDigest(val expired: List<Food>, val today: List<Food>, val tomorrow: List<Food>,
    val inTwoDays: List<Food>) {
    val upcoming get() = today + tomorrow + inTwoDays
    val isEmpty get() = expired.isEmpty() && upcoming.isEmpty()
}
object ExpirationAlertPolicy {
    fun digest(foods: List<Food>, today: LocalDate, settings: AppSettings): AlertDigest {
        val active = foods.filter { it.active }.sortedBy { it.expirationDate }
        val horizon = when {
            settings.alert48h -> 2L
            settings.alert24h -> 1L
            else -> -1L
        }
        fun within(days: Long) = active.filter { it.expirationDate == today.plusDays(days) && days <= horizon }
        return AlertDigest(
            expired = if (horizon >= 0) active.filter { it.expirationDate < today } else emptyList(),
            today = within(0), tomorrow = within(1), inTwoDays = within(2))
    }
}
/** Texto del aviso. Devuelve null si no hay nada que avisar en el chequeo automático. */
object AlertMessage {
    fun build(digest: AlertDigest, manual: Boolean): Pair<String, List<String>>? {
        if (digest.isEmpty) return if (manual) "Todo en orden" to listOf("Ningún alimento vence en las próximas 48 horas.") else null
        fun names(foods: List<Food>) = foods.joinToString(", ") { it.name }
        val lines = buildList {
            if (digest.today.isNotEmpty()) add("Hoy: ${names(digest.today)}")
            if (digest.tomorrow.isNotEmpty()) add("Mañana: ${names(digest.tomorrow)}")
            if (digest.inTwoDays.isNotEmpty()) add("En 2 días: ${names(digest.inTwoDays)}")
            if (digest.expired.isNotEmpty()) add("Ya vencidos, revísalos: ${names(digest.expired)}")
        }
        val count = digest.upcoming.size
        val title = when (count) {
            0 -> "${digest.expired.size} alimento(s) con fecha vencida"
            1 -> "1 alimento por vencer"
            else -> "$count alimentos por vencer"
        }
        return title to lines
    }
}
