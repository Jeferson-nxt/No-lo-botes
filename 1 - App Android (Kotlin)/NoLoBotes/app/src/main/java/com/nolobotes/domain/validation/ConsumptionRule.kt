package com.nolobotes.domain.validation

import com.nolobotes.domain.model.formatQuantity
import java.math.BigDecimal
import java.math.RoundingMode

/** RN-14: un retiro parcial o total debe ser mayor que cero y no superar lo disponible. */
object ConsumptionRule {
    fun parse(raw: String, available: Double): Result<Double> =
        validate(raw.trim().replace(',', '.').toDoubleOrNull(), available)
    fun validate(quantity: Double?, available: Double): Result<Double> = runCatching {
        require(quantity != null && quantity.isFinite() && quantity > 0) { "La cantidad debe ser mayor que cero." }
        require(quantity <= available + 1e-9) { "Solo tienes ${formatQuantity(available)} disponible." }
        minOf(quantity, available)
    }
    /** Lo que queda tras retirar, redondeado para no arrastrar errores de coma flotante. */
    fun remaining(available: Double, retired: Double): Double =
        BigDecimal.valueOf(available - retired).setScale(3, RoundingMode.HALF_UP).toDouble().coerceAtLeast(0.0)
}
