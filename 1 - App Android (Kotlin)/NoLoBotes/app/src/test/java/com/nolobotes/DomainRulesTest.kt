package com.nolobotes

import com.nolobotes.domain.model.*
import com.nolobotes.domain.validation.ConsumptionRule
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

/** Reglas de dominio del sprint 2: retiro parcial, impacto ODS 12 y avisos de vencimiento. */
class DomainRulesTest {
    private val today = LocalDate.of(2026, 10, 14)
    private fun food(name: String, expires: LocalDate) =
        Food(name, 1, name, 1.0, "unidad", "Despensa", today.minusDays(5), expires)

    @Test fun partialRetireAcceptsUpToAvailable() {
        assertEquals(0.5, ConsumptionRule.parse("0,5", 1.0).getOrThrow(), 0.0)
        assertEquals(1.0, ConsumptionRule.parse("1", 1.0).getOrThrow(), 0.0)
        listOf("0", "-1", "", "NaN", "1.01").forEach {
            assertTrue("Debe rechazar $it", ConsumptionRule.parse(it, 1.0).isFailure)
        }
    }
    @Test fun remainingAvoidsFloatingPointLeftovers() {
        assertEquals(0.0, ConsumptionRule.remaining(0.3, 0.1 + 0.2), 0.0)
        assertEquals(0.7, ConsumptionRule.remaining(1.0, 0.3), 0.0)
    }
    @Test fun impactCountsSavedAndWasted() {
        fun mov(outcome: Outcome, at: Long) = Movement("$outcome$at", "f", "Pan", 1.0, "unidad", outcome, at)
        val all = listOf(mov(Outcome.CONSUMIDO, 10), mov(Outcome.USADO, 20), mov(Outcome.REGALADO, 30),
            mov(Outcome.DESPERDICIADO, 40))
        val total = ImpactSummary.of(all)
        assertEquals(4, total.total); assertEquals(3, total.saved); assertEquals(1, total.wasted)
        assertEquals(75, total.savedPercent)
        assertEquals(2, ImpactSummary.of(all, fromMillis = 30).total)
        assertEquals(0, ImpactSummary.of(emptyList()).savedPercent)
    }
    @Test fun alertsFollowPreferences() {
        val foods = listOf(food("Vencido", today.minusDays(1)), food("Hoy", today), food("Mañana", today.plusDays(1)),
            food("En dos días", today.plusDays(2)), food("Lejos", today.plusDays(5)))
        val both = ExpirationAlertPolicy.digest(foods, today, AppSettings())
        assertEquals(listOf("Hoy", "Mañana", "En dos días"), both.upcoming.map { it.name })
        assertEquals(listOf("Vencido"), both.expired.map { it.name })
        val only24 = ExpirationAlertPolicy.digest(foods, today, AppSettings(alert48h = false))
        assertEquals(listOf("Hoy", "Mañana"), only24.upcoming.map { it.name })
        val none = ExpirationAlertPolicy.digest(foods, today, AppSettings(alert48h = false, alert24h = false))
        assertTrue(none.isEmpty)
    }
    @Test fun alertMessageOnlyWhenNeeded() {
        val empty = AlertDigest(emptyList(), emptyList(), emptyList(), emptyList())
        assertNull(AlertMessage.build(empty, manual = false))
        assertEquals("Todo en orden", AlertMessage.build(empty, manual = true)!!.first)
        val digest = AlertDigest(emptyList(), listOf(food("Leche", today)), listOf(food("Pan", today.plusDays(1))), emptyList())
        val (title, lines) = AlertMessage.build(digest, manual = false)!!
        assertEquals("2 alimentos por vencer", title)
        assertEquals(listOf("Hoy: Leche", "Mañana: Pan"), lines)
    }
    @Test fun quantitiesPrintWithoutTrailingZeros() {
        assertEquals("2", formatQuantity(2.0)); assertEquals("1.5", formatQuantity(1.50)); assertEquals("0.33", formatQuantity(1.0 / 3))
    }
}
