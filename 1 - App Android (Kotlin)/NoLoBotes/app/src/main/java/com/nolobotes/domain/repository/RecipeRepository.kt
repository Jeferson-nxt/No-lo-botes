package com.nolobotes.domain.repository

import com.nolobotes.domain.model.*

sealed interface RecipeResult {
    /** [apiTerm]: ingrediente enviado a la API (traducido al inglés si hizo falta). */
    data class Success(val recipes: List<Recipe>, val origin: DataOrigin, val apiTerm: String,
        val savedAt: Long? = null) : RecipeResult
    data class Failure(val message: String, val httpCode: Int? = null) : RecipeResult
}
sealed interface RecipeDetailResult {
    data class Success(val detail: RecipeDetail, val origin: DataOrigin) : RecipeDetailResult
    data class Failure(val message: String, val httpCode: Int? = null) : RecipeDetailResult
}
/** Evidencia de una llamada real: método, endpoint, código HTTP y tiempo. */
data class ServiceCheck(val method: String, val endpoint: String, val httpCode: Int?,
    val millis: Long, val message: String)
interface RecipeRepository {
    suspend fun search(ingredient: String): RecipeResult
    suspend fun detail(id: String): RecipeDetailResult
    suspend fun checkService(): ServiceCheck
}
