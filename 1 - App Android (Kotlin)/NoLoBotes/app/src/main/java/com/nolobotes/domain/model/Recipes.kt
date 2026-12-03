package com.nolobotes.domain.model

data class Recipe(val id: String, val title: String, val imageUrl: String?, val area: String?)
data class RecipeIngredient(val name: String, val measure: String)
data class RecipeDetail(
    val id: String, val title: String, val imageUrl: String?, val category: String?, val area: String?,
    val instructions: String, val ingredients: List<RecipeIngredient>, val sourceUrl: String?
)
/** De dónde vino el dato: la API en este momento o la copia guardada en Room. */
enum class DataOrigin { NETWORK, CACHE }
