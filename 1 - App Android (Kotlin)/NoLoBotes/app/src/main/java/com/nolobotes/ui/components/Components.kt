package com.nolobotes.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.nolobotes.R
import com.nolobotes.domain.model.ExpirationStatus
import com.nolobotes.domain.model.SyncState

@Composable
fun ErrorNotice(message: String, retry: (() -> Unit)? = null) {
    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.errorContainer)) {
        Column(Modifier.fillMaxWidth().padding(16.dp)) {
            Text(message, color = MaterialTheme.colorScheme.onErrorContainer)
            if (retry != null) TextButton(onClick = retry) { Text("Reintentar") }
        }
    }
}
@Composable
fun EmptyNotice(title: String, detail: String) {
    Column(Modifier.fillMaxWidth().padding(vertical = 32.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleLarge)
        Text(detail, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
@Composable
fun InfoBanner(text: String, modifier: Modifier = Modifier) {
    Surface(modifier.fillMaxWidth(), shape = RoundedCornerShape(12.dp),
        color = MaterialTheme.colorScheme.secondaryContainer) {
        Text(text, Modifier.padding(12.dp), style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSecondaryContainer)
    }
}
/** Colores del estado: el texto acompaña siempre al color (no se comunica solo con color, PB-14). */
@Composable
fun statusColors(status: ExpirationStatus): Pair<Color, Color> = with(MaterialTheme.colorScheme) {
    when (status) {
        ExpirationStatus.EXPIRED -> errorContainer to onErrorContainer
        ExpirationStatus.TODAY, ExpirationStatus.SOON -> tertiaryContainer to onTertiaryContainer
        ExpirationStatus.OK -> primaryContainer to onPrimaryContainer
    }
}
@Composable
fun StatusBadge(status: ExpirationStatus) {
    val (container, content) = statusColors(status)
    Text(status.label, Modifier.clip(RoundedCornerShape(50)).background(container)
        .padding(horizontal = 10.dp, vertical = 4.dp),
        style = MaterialTheme.typography.labelMedium, color = content, fontWeight = FontWeight.SemiBold)
}
/** Si el servidor ya tiene el alimento. El texto acompaña al ícono: no se comunica solo con color. */
@Composable
fun SyncLabel(state: SyncState) {
    val synced = state == SyncState.SINCRONIZADO
    val text = when (state) {
        SyncState.SINCRONIZADO -> "En el servidor"
        SyncState.PENDIENTE -> "Cambios por subir"
        SyncState.LOCAL -> "Por subir"
    }
    val color = if (synced) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
    Row(Modifier.semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(if (synced) R.drawable.ic_cloud_done else R.drawable.ic_cloud_upload), null,
            Modifier.size(16.dp), tint = color)
        Spacer(Modifier.width(4.dp))
        Text(text, style = MaterialTheme.typography.labelMedium, color = color)
    }
}
@Composable
fun StatCard(value: String, label: String, modifier: Modifier = Modifier, emphasis: Boolean = false) {
    val color = if (emphasis) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceContainerHigh
    Card(modifier, colors = CardDefaults.cardColors(containerColor = color)) {
        Column(Modifier.padding(14.dp).semantics(mergeDescendants = true) {}) {
            Text(value, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text(label, style = MaterialTheme.typography.bodySmall)
        }
    }
}
/** Barra horizontal simple para el gráfico de destinos; describe su valor a TalkBack. */
@Composable
fun BarRow(label: String, count: Int, max: Int, color: Color) {
    val fraction = if (max == 0) 0f else count.toFloat() / max
    Column(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = "$label: $count" },
        verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(label, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
            Text("$count", style = MaterialTheme.typography.labelLarge)
        }
        Box(Modifier.fillMaxWidth().height(10.dp).clip(RoundedCornerShape(50))
            .background(MaterialTheme.colorScheme.surfaceContainerHigh)) {
            Box(Modifier.fillMaxWidth(fraction).fillMaxHeight().clip(RoundedCornerShape(50)).background(color))
        }
    }
}
@Composable
fun SectionTitle(text: String) {
    Text(text, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.primary,
        modifier = Modifier.padding(top = 8.dp))
}
