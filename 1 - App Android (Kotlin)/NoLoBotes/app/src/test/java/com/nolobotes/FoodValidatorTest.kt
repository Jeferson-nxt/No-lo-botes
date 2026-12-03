package com.nolobotes

import com.nolobotes.domain.validation.*
import com.nolobotes.domain.model.*
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class FoodValidatorTest {
    private val valid = FoodInput("Leche", "1,5", 3, "L", "Refrigerador", "2026-10-14", "2026-10-16")
    @Test fun acceptsCommaAndEqualDates() {
        val result = FoodValidator.validate(valid.copy(expirationDate = valid.entryDate)).getOrThrow()
        assertEquals(1.5, result.quantity, 0.0)
    }
    @Test fun rejectsNonPositiveAndNonFiniteQuantity() {
        listOf("0", "-1", "", "NaN", "Infinity", "1e999").forEach {
            assertTrue("Debe rechazar $it", FoodValidator.validate(valid.copy(quantity = it)).isFailure)
        }
    }
    @Test fun rejectsInvalidNameAndCatalog() {
        assertTrue(FoodValidator.validate(valid.copy(name = " ")).isFailure)
        assertTrue(FoodValidator.validate(valid.copy(categoryId = 999)).isFailure)
        assertTrue(FoodValidator.validate(valid.copy(unit = "caja")).isFailure)
        assertTrue(FoodValidator.validate(valid.copy(location = "otro")).isFailure)
    }
    @Test fun rejectsInvalidAndInvertedDates() {
        assertTrue(FoodValidator.validate(valid.copy(expirationDate = "2026-10-13")).isFailure)
        assertTrue(FoodValidator.validate(valid.copy(expirationDate = "2026-02-30")).isFailure)
    }
    @Test fun expirationBoundaries() {
        val today = LocalDate.of(2026, 10, 14)
        val food = Food("1", 3, "Leche", 1.0, "L", "Refrigerador", today.minusDays(3), today)
        assertEquals(ExpirationStatus.EXPIRED, food.copy(expirationDate = today.minusDays(1)).expirationStatus(today))
        assertEquals(ExpirationStatus.TODAY, food.expirationStatus(today))
        assertEquals(ExpirationStatus.SOON, food.copy(expirationDate = today.plusDays(2)).expirationStatus(today))
        assertEquals(ExpirationStatus.OK, food.copy(expirationDate = today.plusDays(3)).expirationStatus(today))
    }
}
