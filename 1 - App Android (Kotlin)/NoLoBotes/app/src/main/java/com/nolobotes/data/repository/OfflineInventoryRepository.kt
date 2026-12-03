package com.nolobotes.data.repository

import androidx.room.withTransaction
import com.nolobotes.data.local.NoLoBotesDatabase
import com.nolobotes.data.local.entity.MovimientoAlimentoEntity
import com.nolobotes.data.mapper.*
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.InventoryRepository
import com.nolobotes.domain.validation.ConsumptionRule
import com.nolobotes.domain.validation.FoodValidator
import kotlinx.coroutines.flow.map
import java.util.UUID

/** [activeProfile] se lee al guardar: el autor queda en el teléfono aunque no haya conexión. */
class OfflineInventoryRepository(private val database: NoLoBotesDatabase,
    private val activeProfile: suspend () -> Profile? = { null }) : InventoryRepository {
    private val dao = database.alimentoDao()
    override fun observeFoods() = dao.observeActivos().map { rows -> rows.map { it.toDomain() } }
    override fun observeHistory() = dao.observeHistory().map { rows -> rows.map { it.toDomain() } }
    override suspend fun getFood(id: String) = dao.getById(id)?.toDomain()
    override suspend fun saveFood(food: Food, isNew: Boolean) {
        FoodValidator.requireValid(food)
        require(food.active) { "Solo se pueden guardar alimentos activos." }
        val author = if (isNew) activeProfile() else null
        database.withTransaction {
            if (isNew) dao.insert(food.copy(registeredById = author?.id, registeredBy = author?.name).toEntity(SyncState.LOCAL)) else {
                val current = dao.getById(food.id)
                check(current != null && current.activo) { "El alimento ya no está disponible." }
                // Si el servidor ya lo tenía, el cambio queda pendiente de subir (PUT); si no, sigue esperando su POST.
                val state = if (current.syncState == SyncState.LOCAL.name) SyncState.LOCAL else SyncState.PENDIENTE
                // Editar no cambia quién lo registró.
                check(dao.update(food.copy(registeredById = current.registradoPorId, registeredBy = current.registradoPor).toEntity(state)) == 1)
            }
        }
    }
    override suspend fun retireFood(id: String, outcome: Outcome, quantity: Double) {
        val author = activeProfile()
        database.withTransaction {
            val food = checkNotNull(dao.getById(id)) { "Alimento no encontrado." }
            check(food.activo) { "Este alimento ya fue retirado." }
            val retired = ConsumptionRule.validate(quantity, food.cantidad).getOrThrow()
            val left = ConsumptionRule.remaining(food.cantidad, retired)
            val now = System.currentTimeMillis()
            // Movimiento y cambio de inventario en la misma transacción (RN-07, trazabilidad).
            if (left == 0.0) check(dao.markInactive(id, now) == 1)
            else check(dao.updateQuantity(id, left, now) == 1)
            dao.insertMovement(MovimientoAlimentoEntity(UUID.randomUUID().toString(), id,
                food.nombre, retired, food.unidad, outcome.name, now, perfilId = author?.id, perfilNombre = author?.name))
        }
    }
}
