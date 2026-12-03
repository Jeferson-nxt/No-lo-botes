package com.nolobotes.data.local

import androidx.room.withTransaction
import com.nolobotes.data.local.entity.*
import com.nolobotes.domain.model.*

/** Caché local de recetas. Contrato propio para probar el repositorio REST sin Room. */
interface RecipeCache {
    suspend fun saveSearch(term: String, recipes: List<Recipe>, now: Long)
    suspend fun search(term: String): Pair<List<Recipe>, Long?>
    suspend fun saveDetail(detail: RecipeDetail, now: Long)
    suspend fun detail(id: String): RecipeDetail?
}
class RoomRecipeCache(private val database: NoLoBotesDatabase) : RecipeCache {
    private val dao = database.recetaDao()
    override suspend fun saveSearch(term: String, recipes: List<Recipe>, now: Long) = database.withTransaction {
        // Conserva instrucciones ya guardadas: una búsqueda solo trae título e imagen.
        dao.upsertRecetas(recipes.map { r ->
            val saved = dao.receta(r.id)
            saved?.copy(titulo = r.title, imagenUrl = r.imageUrl, area = r.area ?: saved.area)
                ?: RecetaEntity(r.id, r.title, r.imageUrl, null, r.area, null, null, now)
        })
        dao.borrarBusqueda(term)
        dao.insertarBusqueda(recipes.mapIndexed { i, r -> BusquedaRecetaEntity(term, r.id, i, now) })
    }
    override suspend fun search(term: String) =
        dao.recetasDeBusqueda(term).map { Recipe(it.idReceta, it.titulo, it.imagenUrl, it.area) } to dao.fechaBusqueda(term)
    override suspend fun saveDetail(detail: RecipeDetail, now: Long) = database.withTransaction {
        dao.upsertRecetas(listOf(RecetaEntity(detail.id, detail.title, detail.imageUrl, detail.category,
            detail.area, detail.instructions, detail.sourceUrl, now)))
        dao.borrarIngredientes(detail.id)
        dao.insertarIngredientes(detail.ingredients.mapIndexed { i, ing ->
            IngredienteRecetaEntity(detail.id, i, ing.name, ing.measure) })
    }
    override suspend fun detail(id: String): RecipeDetail? {
        val row = dao.receta(id) ?: return null
        val instructions = row.instrucciones ?: return null
        return RecipeDetail(row.idReceta, row.titulo, row.imagenUrl, row.categoria, row.area, instructions,
            dao.ingredientes(id).map { RecipeIngredient(it.nombre, it.medida) }, row.fuenteUrl)
    }
}
