package com.nolobotes.data.local.dao

import androidx.room.*
import com.nolobotes.data.local.entity.*
import kotlinx.coroutines.flow.Flow

@Dao
interface AlimentoDao {
    @Query("SELECT * FROM alimentos WHERE activo = 1 ORDER BY fechaVencimiento, nombre")
    fun observeActivos(): Flow<List<AlimentoEntity>>
    @Query("SELECT * FROM alimentos WHERE idAlimento = :id LIMIT 1")
    suspend fun getById(id: String): AlimentoEntity?
    @Insert suspend fun insert(food: AlimentoEntity)
    @Update suspend fun update(food: AlimentoEntity): Int
    // Un retiro cambia el alimento: si el servidor ya lo tenía, queda PENDIENTE de subir (PUT).
    @Query("""UPDATE alimentos SET activo = 0, updatedAt = :now,
        syncState = CASE syncState WHEN 'LOCAL' THEN 'LOCAL' ELSE 'PENDIENTE' END
        WHERE idAlimento = :id AND activo = 1""")
    suspend fun markInactive(id: String, now: Long): Int
    @Query("""UPDATE alimentos SET cantidad = :cantidad, updatedAt = :now,
        syncState = CASE syncState WHEN 'LOCAL' THEN 'LOCAL' ELSE 'PENDIENTE' END
        WHERE idAlimento = :id AND activo = 1""")
    suspend fun updateQuantity(id: String, cantidad: Double, now: Long): Int
    @Query("SELECT * FROM movimientos ORDER BY fechaResultado DESC")
    fun observeHistory(): Flow<List<MovimientoAlimentoEntity>>
    @Insert suspend fun insertMovement(movement: MovimientoAlimentoEntity)
}
