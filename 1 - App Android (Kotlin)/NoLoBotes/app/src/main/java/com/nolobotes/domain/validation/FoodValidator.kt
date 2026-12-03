package com.nolobotes.domain.validation

import com.nolobotes.domain.model.Catalog
import com.nolobotes.domain.model.Food
import java.time.LocalDate

data class FoodInput(val name: String, val quantity: String, val categoryId: Int,
    val unit: String, val location: String, val entryDate: String, val expirationDate: String)
data class ValidatedFood(val name: String, val quantity: Double, val entry: LocalDate, val expiration: LocalDate)
object FoodValidator {
    fun validate(input: FoodInput): Result<ValidatedFood> = runCatching {
        require(input.name.isNotBlank()) { "Escribe el nombre del alimento." }
        require(input.name.trim().length <= 80) { "El nombre debe tener hasta 80 caracteres." }
        val quantity = input.quantity.trim().replace(',', '.').toDoubleOrNull()
        require(quantity != null && quantity.isFinite() && quantity > 0) { "La cantidad debe ser un número mayor que cero." }
        require(Catalog.categories.any { it.id == input.categoryId }) { "Selecciona una categoría válida." }
        require(input.unit in Catalog.units) { "Selecciona una unidad válida." }
        require(input.location in Catalog.locations) { "Selecciona una ubicación válida." }
        val entry = parseDate(input.entryDate, "ingreso")
        val expiry = parseDate(input.expirationDate, "vencimiento")
        require(expiry >= entry) { "El vencimiento no puede ser anterior al ingreso." }
        ValidatedFood(input.name.trim(), quantity, entry, expiry)
    }
    private fun parseDate(raw: String, label: String): LocalDate =
        try { LocalDate.parse(raw.trim()) } catch (_: java.time.format.DateTimeParseException) {
            throw IllegalArgumentException("La fecha de $label debe ser válida: AAAA-MM-DD.")
        }
    fun requireValid(food: Food) {
        validate(FoodInput(food.name, food.quantity.toString(), food.categoryId, food.unit,
            food.location, food.entryDate.toString(), food.expirationDate.toString())).getOrThrow()
    }
}
