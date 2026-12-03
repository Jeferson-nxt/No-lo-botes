package com.nolobotes.domain.model

import kotlin.math.roundToInt

/** Resumen de destinos para el indicador ODS 12.3: cuánto se aprovechó y cuánto se perdió. */
data class ImpactSummary(val total: Int, val counts: Map<Outcome, Int>) {
    val wasted get() = counts[Outcome.DESPERDICIADO] ?: 0
    val saved get() = total - wasted
    val savedPercent get() = if (total == 0) 0 else (saved * 100.0 / total).roundToInt()
    fun count(outcome: Outcome) = counts[outcome] ?: 0
    companion object {
        fun of(movements: List<Movement>, fromMillis: Long = Long.MIN_VALUE): ImpactSummary {
            val inRange = movements.filter { it.timestamp >= fromMillis }
            return ImpactSummary(inRange.size, inRange.groupingBy { it.outcome }.eachCount())
        }
    }
}
