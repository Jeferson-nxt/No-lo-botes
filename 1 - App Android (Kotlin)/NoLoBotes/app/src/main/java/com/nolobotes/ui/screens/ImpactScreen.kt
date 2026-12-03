package com.nolobotes.ui.screens

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.nolobotes.domain.model.*
import com.nolobotes.ui.components.*
import com.nolobotes.viewmodel.ImpactUiState
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

private val moment = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm")

@Composable
fun ImpactScreen(state: ImpactUiState, onRetry: () -> Unit) {
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Text("Cada alimento cuenta", style = MaterialTheme.typography.headlineSmall)
            Text("ODS 12.3: reducir a la mitad el desperdicio de alimentos en los hogares.",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (state.loading) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
        state.error?.let { item { ErrorNotice(it, onRetry) } }
        if (!state.loading && state.error == null && state.total.total == 0) item {
            EmptyNotice("Aún no hay movimientos", "Cuando uses, regales o descartes un alimento, aquí verás tu impacto.")
        }
        if (state.total.total > 0) {
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    StatCard("${state.month.savedPercent} %", "aprovechado este mes", Modifier.weight(1f), emphasis = true)
                    StatCard("${state.month.wasted}", "desperdiciados este mes", Modifier.weight(1f))
                }
            }
            item { SummaryCard("Total registrado", state.total) }
        }
        if (state.movements.isNotEmpty()) item { SectionTitle("Historial") }
        items(state.movements, key = { it.id }) { item ->
            ListItem(
                headlineContent = { Text(item.foodName) },
                supportingContent = { Text((item.profile?.let { "$it · " } ?: "") + "${formatQuantity(item.quantity)} ${item.unit} · " +
                    Instant.ofEpochMilli(item.timestamp).atZone(ZoneId.systemDefault()).format(moment)) },
                trailingContent = { Text(item.outcome.label, style = MaterialTheme.typography.labelLarge,
                    color = if (item.outcome.saved) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error) })
        }
    }
}

@Composable
private fun SummaryCard(title: String, summary: ImpactSummary) {
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                Text("${summary.total} " + if (summary.total == 1) "retiro" else "retiros", style = MaterialTheme.typography.labelLarge)
            }
            val max = Outcome.entries.maxOf { summary.count(it) }
            Outcome.entries.forEach { outcome ->
                BarRow(outcome.label, summary.count(outcome), max,
                    if (outcome.saved) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error)
            }
            Text("Aprovechaste ${summary.saved} de ${summary.total} (${summary.savedPercent} %).",
                style = MaterialTheme.typography.bodyMedium)
        }
    }
}
