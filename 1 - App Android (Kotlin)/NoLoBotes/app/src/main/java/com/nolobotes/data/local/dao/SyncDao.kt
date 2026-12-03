package com.nolobotes.data.local.dao

import androidx.room.*
import com.nolobotes.data.local.entity.*
import kotlinx.coroutines.flow.Flow

/** Consultas de la sincronización con el servidor: qué falta subir y qué confirmó el servidor. */
@Dao
interface SyncDao {
    @Query("""SELECT (SELECT COUNT(*) FROM alimentos WHERE syncState != 'SINCRONIZADO')
        + (SELECT COUNT(*) FROM movimientos WHERE syncState != 'SINCRONIZADO')""")
    fun observePending(): Flow<Int>
    @Query("SELECT COUNT(*) FROM alimentos WHERE activo = 1 AND syncState = 'SINCRONIZADO'")
    fun observeBackedUp(): Flow<Int>
    @Query("SELECT * FROM alimentos WHERE syncState != 'SINCRONIZADO' ORDER BY updatedAt")
    suspend fun pendingFoods(): List<AlimentoEntity>
    @Query("SELECT * FROM movimientos WHERE syncState != 'SINCRONIZADO' ORDER BY fechaResultado")
    suspend fun pendingMovements(): List<MovimientoAlimentoEntity>
    /** Solo si nadie lo cambió mientras viajaba la solicitud (mismo updatedAt); si no, sigue pendiente. */
    @Query("UPDATE alimentos SET syncState = 'SINCRONIZADO' WHERE idAlimento = :id AND updatedAt = :sentUpdatedAt")
    suspend fun markFoodSynced(id: String, sentUpdatedAt: Long): Int
    @Query("SELECT idAlimento FROM alimentos WHERE syncState = 'SINCRONIZADO'")
    suspend fun syncedFoodIds(): List<String>
    /** El servidor ya no los tiene (por ejemplo, se reinició su base): se vuelven a subir con POST. */
    @Query("UPDATE alimentos SET syncState = 'LOCAL' WHERE idAlimento IN (:ids) AND syncState = 'SINCRONIZADO'")
    suspend fun markFoodsForUpload(ids: List<String>): Int
    @Query("UPDATE movimientos SET syncState = 'SINCRONIZADO' WHERE idMovimiento = :id")
    suspend fun markMovementSynced(id: String): Int
    @Query("SELECT idMovimiento FROM movimientos")
    suspend fun movementIds(): List<String>
    @Query("SELECT idMovimiento FROM movimientos WHERE syncState = 'SINCRONIZADO'")
    suspend fun syncedMovementIds(): List<String>
    @Query("UPDATE movimientos SET syncState = 'PENDIENTE' WHERE idMovimiento IN (:ids) AND syncState = 'SINCRONIZADO'")
    suspend fun markMovementsForUpload(ids: List<String>): Int
    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insertMovementIfAbsent(movement: MovimientoAlimentoEntity): Long
    @Query("SELECT COUNT(*) FROM movimientos WHERE idAlimento = :id")
    suspend fun movementCount(id: String): Int
    @Query("DELETE FROM alimentos WHERE idAlimento = :id")
    suspend fun deleteFood(id: String): Int
    // Al cerrar sesión o cambiar de familia. Primero los retiros: su llave foránea es RESTRICT.
    @Query("DELETE FROM movimientos")
    suspend fun deleteAllMovements(): Int
    @Query("DELETE FROM alimentos")
    suspend fun deleteAllFoods(): Int
}
