package com.nolobotes.ui.screens

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import com.nolobotes.domain.model.DataOrigin
import com.nolobotes.ui.components.*
import com.nolobotes.viewmodel.RecipeDetailUiState
import com.nolobotes.viewmodel.RecipesUiState
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

@Composable
fun RecipesScreen(state: RecipesUiState, onQuery: (String) -> Unit, onSearch: () -> Unit,
    onSuggestion: (String) -> Unit, onOpen: (String) -> Unit) {
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Text("¿Qué cocino con esto?", style = MaterialTheme.typography.headlineSmall)
            Text("Busca recetas con lo que tienes, empezando por lo que vence antes.",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        item {
            OutlinedTextField(state.query, onQuery, Modifier.fillMaxWidth(), label = { Text("Ingrediente") },
                placeholder = { Text("Ej.: pollo, tomate, arroz") }, singleLine = true, enabled = !state.loading,
                leadingIcon = { Icon(Icons.Filled.Search, null) },
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { onSearch() }))
        }
        if (state.suggestions.isNotEmpty()) item {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("De tu inventario", style = MaterialTheme.typography.titleSmall)
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    state.suggestions.forEach { name ->
                        SuggestionChip(onClick = { onSuggestion(name) }, label = { Text(name) }, enabled = !state.loading)
                    }
                }
            }
        }
        item {
            Button(onClick = onSearch, enabled = !state.loading && state.query.isNotBlank(), modifier = Modifier.fillMaxWidth()) {
                Text(if (state.loading) "Buscando…" else "Buscar recetas")
            }
        }
        if (state.loading) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
        state.error?.let { item { ErrorNotice(it, onSearch) } }
        if (state.origin == DataOrigin.CACHE) item {
            InfoBanner("Sin conexión: mostrando la última búsqueda guardada" +
                (state.savedAt?.let { " (" + format(it) + ")" } ?: "") + ".")
        }
        if (state.searched && !state.loading && state.error == null && state.recipes.isEmpty()) item {
            EmptyNotice("Sin recetas para “${state.query}”", "Prueba con el ingrediente principal (por ejemplo «pollo» en vez de «pechuga deshuesada»).")
        }
        if (state.recipes.isNotEmpty()) item {
            Text("${state.recipes.size} recetas · ingrediente buscado: ${state.apiTerm}", style = MaterialTheme.typography.labelLarge)
        }
        items(state.recipes, key = { it.id }) { recipe ->
            Card(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = "Ver receta") { onOpen(recipe.id) }) {
                Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    AsyncImage(model = recipe.imageUrl?.let { "$it/small" }, contentDescription = null,
                        contentScale = ContentScale.Crop, modifier = Modifier.size(72.dp).clip(RoundedCornerShape(12.dp)))
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(recipe.title, style = MaterialTheme.typography.titleMedium)
                        recipe.area?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                    }
                }
            }
        }
        item {
            Text("Recetas de TheMealDB (en inglés). Tu inventario no se envía: solo el ingrediente buscado.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun RecipeDetailScreen(state: RecipeDetailUiState, onRetry: () -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (state.loading) LinearProgressIndicator(Modifier.fillMaxWidth())
        state.error?.let { ErrorNotice(it, onRetry) }
        val detail = state.detail ?: return@Column
        AsyncImage(model = detail.imageUrl?.let { "$it/medium" }, contentDescription = "Foto de ${detail.title}",
            contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxWidth().aspectRatio(16f / 10f).clip(RoundedCornerShape(16.dp)))
        Text(detail.title, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold)
        Text(listOfNotNull(detail.category, detail.area).joinToString(" · "),
            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (state.origin == DataOrigin.CACHE) InfoBanner("Guardada en tu teléfono: disponible sin Internet.")
        SectionTitle("Ingredientes (${detail.ingredients.size})")
        detail.ingredients.forEach { ing ->
            Row(Modifier.fillMaxWidth()) {
                Text("• ${ing.name}", Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
                Text(ing.measure, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        SectionTitle("Preparación")
        Text(detail.instructions, style = MaterialTheme.typography.bodyLarge)
        detail.sourceUrl?.let { Text("Fuente: $it", style = MaterialTheme.typography.bodySmall) }
    }
}

private fun format(millis: Long) = Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault())
    .format(DateTimeFormatter.ofPattern("dd/MM HH:mm"))
