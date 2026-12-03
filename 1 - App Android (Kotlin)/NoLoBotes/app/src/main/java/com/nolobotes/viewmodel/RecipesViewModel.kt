package com.nolobotes.viewmodel

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import java.time.LocalDate

data class RecipesUiState(
    val query: String = "", val suggestions: List<String> = emptyList(), val recipes: List<Recipe> = emptyList(),
    val loading: Boolean = false, val searched: Boolean = false, val error: String? = null,
    val origin: DataOrigin? = null, val savedAt: Long? = null, val apiTerm: String? = null
)
class RecipesViewModel(private val recipes: RecipeRepository, inventory: InventoryRepository,
    handle: SavedStateHandle) : ViewModel() {
    private val state = MutableStateFlow(RecipesUiState(query = handle.get<String>("ingredient").orEmpty()))
    val uiState = state.asStateFlow()
    private var searchJob: Job? = null
    init {
        // Sugerencias: primero lo que vence antes, para recomendar su consumo (PB-05).
        inventory.observeFoods().map { foods ->
            val today = LocalDate.now()
            foods.sortedBy { it.expirationDate }.filter { it.expirationStatus(today) != ExpirationStatus.EXPIRED }
                .map { it.name.trim() }.distinctBy { it.lowercase() }.take(8)
        }.catch { emit(emptyList()) }.onEach { names -> state.update { it.copy(suggestions = names) } }
            .launchIn(viewModelScope)
        if (state.value.query.isNotBlank()) search()
    }
    fun change(query: String) = state.update { it.copy(query = query) }
    fun pick(suggestion: String) { change(suggestion); search() }
    fun search() {
        val query = state.value.query
        if (query.isBlank()) { state.update { it.copy(error = "Escribe un ingrediente.") }; return }
        searchJob?.cancel()
        state.update { it.copy(loading = true, error = null) }
        searchJob = viewModelScope.launch {
            state.update { current ->
                when (val result = recipes.search(query)) {
                    is RecipeResult.Success -> current.copy(recipes = result.recipes, loading = false, searched = true,
                        origin = result.origin, savedAt = result.savedAt, apiTerm = result.apiTerm, error = null)
                    is RecipeResult.Failure -> current.copy(recipes = emptyList(), loading = false, searched = true,
                        origin = null, error = result.message)
                }
            }
        }
    }
}

data class RecipeDetailUiState(val detail: RecipeDetail? = null, val origin: DataOrigin? = null,
    val loading: Boolean = true, val error: String? = null)
class RecipeDetailViewModel(private val recipes: RecipeRepository, handle: SavedStateHandle) : ViewModel() {
    private val id: String = checkNotNull(handle["recipeId"])
    private val state = MutableStateFlow(RecipeDetailUiState())
    val uiState = state.asStateFlow()
    init { load() }
    fun load() {
        state.value = RecipeDetailUiState()
        viewModelScope.launch {
            state.value = when (val result = recipes.detail(id)) {
                is RecipeDetailResult.Success -> RecipeDetailUiState(result.detail, result.origin, loading = false)
                is RecipeDetailResult.Failure -> RecipeDetailUiState(loading = false, error = result.message)
            }
        }
    }
}
