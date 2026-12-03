package com.nolobotes.ui.screens

import androidx.annotation.DrawableRes
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.nolobotes.R
import com.nolobotes.domain.model.*
import com.nolobotes.ui.components.*
import com.nolobotes.viewmodel.*
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

data class InventoryActions(
    val onQuery: (String) -> Unit, val onToggleUrgent: () -> Unit, val onLocation: (String?) -> Unit,
    val onAdd: () -> Unit, val onEdit: (String) -> Unit, val onRecipes: (String) -> Unit,
    val onOpenRetire: (String) -> Unit, val onRetireChange: (String?, Outcome?) -> Unit,
    val onRetireConfirm: () -> Unit, val onRetireDismiss: () -> Unit,
    val onSync: () -> Unit, val onAskDelete: (String) -> Unit, val onDeleteConfirm: () -> Unit,
    val onDeleteDismiss: () -> Unit,
    val onRetry: () -> Unit, val onDismissTip: () -> Unit, val onMessageShown: () -> Unit)

private val dateFormat = DateTimeFormatter.ofPattern("dd/MM/yyyy")
private val timeFormat = DateTimeFormatter.ofPattern("HH:mm")

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InventoryScreen(state: InventoryUiState, showTip: Boolean, actions: InventoryActions) {
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(state.message) {
        state.message?.let { snackbar.showSnackbar(it); actions.onMessageShown() }
    }
    Box(Modifier.fillMaxSize()) {
        // Deslizar hacia abajo vuelve a consultar el servidor (GET) y sube lo pendiente.
        PullToRefreshBox(isRefreshing = state.server is ServerUiState.Syncing, onRefresh = actions.onSync,
            modifier = Modifier.fillMaxSize()) {
            LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)) {
                item {
                    Text("Cuida lo que tienes", style = MaterialTheme.typography.headlineSmall)
                    Text("Consume primero lo que vence antes.", style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (!state.loading && state.summary.total > 0) item {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        StatCard("${state.summary.total}", "en casa", Modifier.weight(1f))
                        StatCard("${state.summary.urgent - state.summary.expired}", "por vencer", Modifier.weight(1f),
                            emphasis = state.summary.urgent > state.summary.expired)
                        StatCard("${state.summary.expired}", "vencidos", Modifier.weight(1f))
                    }
                }
                item { ServerCard(state.server, actions.onSync) }
                if (showTip) item {
                    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer)) {
                        Column(Modifier.padding(16.dp)) {
                            Text("Un pequeño hábito, menos desperdicio", style = MaterialTheme.typography.titleMedium)
                            Text("Registra lo que compras. Tu inventario funciona sin Internet y te avisamos antes de que venza.")
                            TextButton(onClick = actions.onDismissTip) { Text("Entendido") }
                        }
                    }
                }
                item {
                    OutlinedTextField(value = state.query, onValueChange = actions.onQuery, modifier = Modifier.fillMaxWidth(),
                        label = { Text("Buscar alimento") }, singleLine = true,
                        leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) })
                }
                item {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        FilterChip(state.onlyUrgent, actions.onToggleUrgent, { Text("Por vencer") })
                        Catalog.locations.forEach { place ->
                            FilterChip(state.location == place, { actions.onLocation(place) }, { Text(place) })
                        }
                    }
                }
                if (state.loading) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
                state.error?.let { item { ErrorNotice(it, actions.onRetry) } }
                if (!state.loading && state.error == null && state.foods.isEmpty()) item {
                    EmptyNotice(if (state.filtering) "Sin coincidencias" else "Tu inventario empieza aquí",
                        if (state.filtering) "Prueba con otro nombre o quita los filtros." else "Añade tu primer alimento con el botón Registrar.")
                }
                items(state.foods, key = { it.food.id }) { row -> FoodCard(row, state.busy, actions) }
                item {
                    Text("La fecha ayuda a organizarte; no certifica que un alimento sea seguro para consumir.",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        // Sin contentDescription el botón llega a TalkBack sin nombre (uiautomator lo marcaba NAF).
        ExtendedFloatingActionButton(onClick = actions.onAdd, icon = { Icon(Icons.Filled.Add, null) },
            text = { Text("Registrar") }, modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp)
                .semantics { contentDescription = "Registrar alimento" })
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).padding(bottom = 80.dp))
    }
    state.retire?.let { RetireDialog(it, state.busy, actions) }
    state.delete?.let { DeleteDialog(it, state.busy, actions) }
}

private enum class Tone { NEUTRAL, OK, WARNING, ERROR }
private data class ServerLook(@DrawableRes val icon: Int, val title: String, val detail: String, val tone: Tone, val action: String?)

private fun alimentos(n: Int) = if (n == 1) "1 alimento" else "$n alimentos"
private fun cambios(n: Int) = if (n == 1) "1 cambio" else "$n cambios"
private fun pendingNote(n: Int) = when (n) {
    0 -> ""
    1 -> " 1 cambio guardado en el teléfono; se subirá solo."
    else -> " $n cambios guardados en el teléfono; se subirán solos."
}

private fun look(server: ServerUiState): ServerLook = when (server) {
    ServerUiState.Unknown -> ServerLook(R.drawable.ic_cloud_upload, "Servidor NoLoBotes",
        "Aún no se consulta el servidor.", Tone.NEUTRAL, "Sincronizar")
    is ServerUiState.Syncing -> ServerLook(R.drawable.ic_cloud_upload, "Sincronizando con el servidor…",
        if (server.pending > 0) "Subiendo ${cambios(server.pending)}." else "Consultando el inventario respaldado.", Tone.NEUTRAL, null)
    is ServerUiState.Synced -> ServerLook(R.drawable.ic_cloud_done, "Respaldado en el servidor",
        "${alimentos(server.backedUp)} en el servidor · " +
            Instant.ofEpochMilli(server.at).atZone(ZoneId.systemDefault()).format(timeFormat) +
            (if (server.pending > 0) " · ${cambios(server.pending)} por subir" else ""), Tone.OK, "Sincronizar")
    ServerUiState.Empty -> ServerLook(R.drawable.ic_cloud_done, "Servidor conectado",
        "Aún no hay alimentos respaldados. Registra uno y se subirá solo.", Tone.OK, "Sincronizar")
    is ServerUiState.Offline -> ServerLook(R.drawable.ic_cloud_off, "Sin conexión con el servidor",
        server.message + pendingNote(server.pending), Tone.WARNING, "Reintentar")
    is ServerUiState.Error -> ServerLook(R.drawable.ic_cloud_off, "No se pudo sincronizar",
        server.message + pendingNote(server.pending), Tone.ERROR, "Reintentar")
}

/** Estado del respaldo: cargando, éxito, error, sin conexión o vacío, con la acción que corresponde. */
@Composable
private fun ServerCard(server: ServerUiState, onSync: () -> Unit) {
    val look = look(server)
    val (container, content) = with(MaterialTheme.colorScheme) {
        when (look.tone) {
            Tone.NEUTRAL -> surfaceContainerHigh to onSurface
            Tone.OK -> secondaryContainer to onSecondaryContainer
            Tone.WARNING -> tertiaryContainer to onTertiaryContainer
            Tone.ERROR -> errorContainer to onErrorContainer
        }
    }
    Card(colors = CardDefaults.cardColors(containerColor = container, contentColor = content)) {
        Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp, top = 12.dp, bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(look.icon), contentDescription = null)
            Spacer(Modifier.width(12.dp))
            // TalkBack anuncia solo los cambios de estado (por ejemplo, al perder la conexión).
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }) {
                Text(look.title, style = MaterialTheme.typography.titleSmall)
                Text(look.detail, style = MaterialTheme.typography.bodySmall)
            }
            look.action?.let { label ->
                TextButton(onClick = onSync, colors = ButtonDefaults.textButtonColors(contentColor = content)) { Text(label) }
            }
        }
        if (server is ServerUiState.Syncing) LinearProgressIndicator(Modifier.fillMaxWidth())
    }
}

@Composable
private fun FoodCard(row: FoodUiModel, busy: Boolean, actions: InventoryActions) {
    val food = row.food
    Card(Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow)) {
        Column(Modifier.padding(start = 16.dp, end = 8.dp, top = 6.dp, bottom = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(food.name, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                StatusBadge(row.status)
                IconButton(onClick = { actions.onAskDelete(food.id) }, enabled = !busy) {
                    Icon(Icons.Filled.Delete, contentDescription = "Eliminar ${food.name}",
                        tint = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Text("${formatQuantity(food.quantity)} ${food.unit} · ${food.location} · " +
                (Catalog.categories.firstOrNull { it.id == food.categoryId }?.name ?: ""),
                style = MaterialTheme.typography.bodyMedium)
            food.registeredBy?.let {
                Text("Registró $it", style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Row(Modifier.padding(end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Vence: ${food.expirationDate.format(dateFormat)}", style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                SyncLabel(food.syncState)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                TextButton(onClick = { actions.onEdit(food.id) }, enabled = !busy) { Text("Editar") }
                TextButton(onClick = { actions.onOpenRetire(food.id) }, enabled = !busy) { Text("Usar / retirar") }
                TextButton(onClick = { actions.onRecipes(food.name) }) {
                    Icon(painterResource(R.drawable.ic_recipes), null, Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp)); Text("Recetas")
                }
            }
        }
    }
}

@Composable
private fun RetireDialog(dialog: RetireDialogState, busy: Boolean, actions: InventoryActions) {
    AlertDialog(onDismissRequest = actions.onRetireDismiss,
        title = { Text("¿Qué pasó con ${dialog.foodName}?") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("Disponible: ${formatQuantity(dialog.available)} ${dialog.unit}. Si retiras una parte, el resto sigue en tu inventario.")
                OutlinedTextField(dialog.quantity, { actions.onRetireChange(it, null) },
                    label = { Text("Cantidad (${dialog.unit})") }, singleLine = true, enabled = !busy,
                    isError = dialog.error != null,
                    supportingText = dialog.error?.let { { Text(it) } },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    modifier = Modifier.fillMaxWidth())
                Outcome.entries.forEach { outcome ->
                    // Toda la fila es el control (área táctil amplia y un solo anuncio en TalkBack).
                    Row(Modifier.fillMaxWidth().selectable(dialog.outcome == outcome, enabled = !busy,
                        role = Role.RadioButton, onClick = { actions.onRetireChange(null, outcome) })
                        .padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(selected = dialog.outcome == outcome, enabled = !busy, onClick = null)
                        Spacer(Modifier.width(8.dp))
                        Text(outcome.label, color = if (outcome.saved) MaterialTheme.colorScheme.onSurface
                            else MaterialTheme.colorScheme.error)
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = actions.onRetireConfirm, enabled = !busy) { Text("Registrar") } },
        dismissButton = { TextButton(onClick = actions.onRetireDismiss, enabled = !busy) { Text("Cancelar") } })
}

/** Confirmación del DELETE. Mientras el servidor responde, los botones se desactivan (sin envíos duplicados). */
@Composable
private fun DeleteDialog(dialog: DeleteDialogState, busy: Boolean, actions: InventoryActions) {
    AlertDialog(onDismissRequest = actions.onDeleteDismiss,
        icon = { Icon(Icons.Filled.Delete, contentDescription = null) },
        title = { Text("¿Eliminar ${dialog.foodName}?") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Úsalo solo si lo registraste por error. Se borra del servidor y del teléfono, y no se puede deshacer.")
                Text("Si lo consumiste, regalaste o botaste, usa «Usar / retirar» para que cuente en tu impacto.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                dialog.error?.let {
                    Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
                }
            }
        },
        confirmButton = {
            TextButton(onClick = actions.onDeleteConfirm, enabled = !busy,
                colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error)) {
                Text(if (busy) "Eliminando…" else "Eliminar")
            }
        },
        dismissButton = { TextButton(onClick = actions.onDeleteDismiss, enabled = !busy) { Text("Cancelar") } })
}
