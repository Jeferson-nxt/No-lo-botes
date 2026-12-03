package com.nolobotes.data.remote

import retrofit2.Response
import retrofit2.http.GET
import retrofit2.http.Query

/**
 * TheMealDB (https://www.themealdb.com/api.php). Solo lectura: ambos endpoints son GET y devuelven
 * JSON con la forma {"meals": [...]} o {"meals": null} cuando no hay resultados.
 */
interface MealDbApi {
    /** GET filter.php?i={ingrediente} → id, nombre e imagen de cada receta. */
    @GET("filter.php")
    suspend fun filterByIngredient(@Query("i") ingredient: String): Response<MealsDto<MealSummaryDto>>
    /** GET lookup.php?i={id} → detalle con strIngredient1..20 y strMeasure1..20. */
    @GET("lookup.php")
    suspend fun lookup(@Query("i") id: String): Response<MealsDto<Map<String, String?>>>
}
data class MealsDto<T>(val meals: List<T>?)
data class MealSummaryDto(val idMeal: String?, val strMeal: String?, val strMealThumb: String?,
    val strArea: String?, val strCountry: String?)
