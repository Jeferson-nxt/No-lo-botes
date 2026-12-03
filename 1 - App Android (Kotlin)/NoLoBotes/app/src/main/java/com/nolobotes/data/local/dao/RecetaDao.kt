package com.nolobotes.data.local.dao

import androidx.room.*
import com.nolobotes.data.local.entity.*

@Dao
interface RecetaDao {
    @Query("""SELECT r.* FROM recetas r INNER JOIN busquedas_receta b ON b.idReceta = r.idReceta
        WHERE b.termino = :termino ORDER BY b.posicion""")
    suspend fun recetasDeBusqueda(termino: String): List<RecetaEntity>
    @Query("SELECT MAX(fechaBusqueda) FROM busquedas_receta WHERE termino = :termino")
    suspend fun fechaBusqueda(termino: String): Long?
    @Query("SELECT * FROM recetas WHERE idReceta = :id LIMIT 1")
    suspend fun receta(id: String): RecetaEntity?
    @Query("SELECT * FROM ingredientes_receta WHERE idReceta = :id ORDER BY posicion")
    suspend fun ingredientes(id: String): List<IngredienteRecetaEntity>
    // @Upsert actualiza sin borrar la fila; REPLACE eliminaría en cascada sus ingredientes.
    @Upsert suspend fun upsertRecetas(recetas: List<RecetaEntity>)
    @Query("DELETE FROM busquedas_receta WHERE termino = :termino")
    suspend fun borrarBusqueda(termino: String)
    @Insert suspend fun insertarBusqueda(filas: List<BusquedaRecetaEntity>)
    @Query("DELETE FROM ingredientes_receta WHERE idReceta = :id")
    suspend fun borrarIngredientes(id: String)
    @Insert suspend fun insertarIngredientes(filas: List<IngredienteRecetaEntity>)
}
