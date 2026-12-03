package com.nolobotes.data.repository

import com.nolobotes.data.local.RecipeCache
import com.nolobotes.data.remote.IngredientTranslator
import com.nolobotes.data.remote.MealDbApi
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import com.google.gson.stream.MalformedJsonException
import kotlinx.coroutines.CancellationException
import java.io.IOException

/**
 * Recetas con política offline-first:
 * - búsqueda: primero la red; si no hay conexión, la última respuesta guardada en Room;
 * - detalle: primero Room (una receta no cambia); si no está, la red y se guarda.
 */
class MealDbRecipeRepository(private val api: MealDbApi, private val cache: RecipeCache,
    private val clock: () -> Long = System::currentTimeMillis) : RecipeRepository {

    override suspend fun search(ingredient: String): RecipeResult {
        if (ingredient.isBlank()) return RecipeResult.Failure("Escribe un ingrediente.")
        val (term, _) = IngredientTranslator.toApi(ingredient)
        return try {
            val response = api.filterByIngredient(term)
            if (!response.isSuccessful) return fromCacheOr(term, HttpErrors.message(response.code()), response.code())
            val recipes = response.body()?.meals.orEmpty().mapNotNull { dto ->
                val id = dto.idMeal ?: return@mapNotNull null
                // La API llena strArea o strCountry según la receta.
                Recipe(id, dto.strMeal ?: "Receta $id", dto.strMealThumb, dto.strArea ?: dto.strCountry)
            }
            keep { cache.saveSearch(term, recipes, clock()) }
            RecipeResult.Success(recipes, DataOrigin.NETWORK, term)
        } catch (e: CancellationException) { throw e
        // MalformedJsonException también es IOException: va antes para no confundir un JSON roto con "sin conexión".
        } catch (_: MalformedJsonException) { fromCacheOr(term, "El servicio devolvió datos no válidos.")
        } catch (_: IOException) { fromCacheOr(term, "Sin conexión con el servicio de recetas.")
        } catch (_: RuntimeException) { fromCacheOr(term, "El servicio devolvió datos no válidos.") }
    }

    /** Si guardar en Room falla (p. ej. disco lleno) la respuesta de la red se muestra igual. */
    private suspend fun keep(save: suspend () -> Unit) {
        try { save() } catch (e: CancellationException) { throw e } catch (_: Exception) { }
    }

    private suspend fun fromCacheOr(term: String, message: String, code: Int? = null): RecipeResult {
        val (saved, at) = cache.search(term)
        return if (saved.isNotEmpty()) RecipeResult.Success(saved, DataOrigin.CACHE, term, at)
        else RecipeResult.Failure(message, code)
    }

    override suspend fun detail(id: String): RecipeDetailResult {
        cache.detail(id)?.let { return RecipeDetailResult.Success(it, DataOrigin.CACHE) }
        return try {
            val response = api.lookup(id)
            if (!response.isSuccessful) return RecipeDetailResult.Failure(HttpErrors.message(response.code()), response.code())
            val meal = response.body()?.meals?.firstOrNull()
                ?: return RecipeDetailResult.Failure(HttpErrors.message(404), 404)
            val detail = toDetail(id, meal)
            keep { cache.saveDetail(detail, clock()) }
            RecipeDetailResult.Success(detail, DataOrigin.NETWORK)
        } catch (e: CancellationException) { throw e
        } catch (_: MalformedJsonException) { RecipeDetailResult.Failure("El servicio devolvió datos no válidos.")
        } catch (_: IOException) { RecipeDetailResult.Failure("Sin conexión. Abre esta receta cuando tengas Internet.")
        } catch (_: RuntimeException) { RecipeDetailResult.Failure("El servicio devolvió datos no válidos.") }
    }

    override suspend fun checkService(): ServiceCheck {
        val start = System.nanoTime()
        fun elapsed() = (System.nanoTime() - start) / 1_000_000
        return try {
            val response = api.filterByIngredient("chicken")
            val count = response.body()?.meals?.size ?: 0
            ServiceCheck("GET", "filter.php?i=chicken", response.code(), elapsed(),
                if (response.isSuccessful) "${response.code()} OK · $count recetas en JSON" else HttpErrors.message(response.code()))
        } catch (e: CancellationException) { throw e
        } catch (_: MalformedJsonException) { ServiceCheck("GET", "filter.php?i=chicken", null, elapsed(), "Respuesta no válida")
        } catch (_: IOException) { ServiceCheck("GET", "filter.php?i=chicken", null, elapsed(), "Sin conexión")
        } catch (_: RuntimeException) { ServiceCheck("GET", "filter.php?i=chicken", null, elapsed(), "Respuesta no válida") }
    }

    companion object {
        /** strIngredientN / strMeasureN (N = 1..20) → lista ordenada sin huecos. */
        fun toDetail(id: String, meal: Map<String, String?>): RecipeDetail {
            val ingredients = (1..20).mapNotNull { n ->
                val name = meal["strIngredient$n"]?.trim().orEmpty()
                if (name.isEmpty()) null else RecipeIngredient(name, meal["strMeasure$n"]?.trim().orEmpty())
            }
            return RecipeDetail(meal["idMeal"] ?: id, meal["strMeal"] ?: "Receta $id", meal["strMealThumb"],
                meal["strCategory"], meal["strArea"] ?: meal["strCountry"], meal["strInstructions"]?.trim().orEmpty(), ingredients,
                meal["strSource"]?.takeIf { it.isNotBlank() })
        }
    }
}

/** Códigos HTTP traducidos a mensajes para el usuario. */
object HttpErrors {
    fun message(code: Int): String = when (code) {
        400, 422 -> "La solicitud no es válida ($code)."
        401, 403 -> "El servicio rechazó el acceso ($code)."
        404 -> "No se encontró el recurso (404)."
        408 -> "El servicio tardó demasiado (408)."
        429 -> "Demasiadas solicitudes; intenta en un momento (429)."
        in 500..599 -> "El servicio de recetas no está disponible ($code)."
        else -> "La solicitud no pudo completarse ($code)."
    }
}
