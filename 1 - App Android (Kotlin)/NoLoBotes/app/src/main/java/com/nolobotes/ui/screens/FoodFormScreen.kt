package com.nolobotes.ui.screens

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.nolobotes.domain.model.Catalog
import com.nolobotes.domain.validation.FoodInput
import com.nolobotes.ui.components.ErrorNotice
import com.nolobotes.viewmodel.FoodFormUiState
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

private val shown = DateTimeFormatter.ofPattern("dd/MM/yyyy")

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun FoodFormScreen(state: FoodFormUiState, onChange: (FoodInput) -> Unit, onExpiresIn: (Long) -> Unit, onSave: () -> Unit) {
    val input = state.input
    val enabled = !state.loading && !state.saving && state.editable
    var picking by rememberSaveable { mutableStateOf<String?>(null) }
    Column(Modifier.fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Todos los campos son obligatorios.", style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        if (state.loading || state.saving) LinearProgressIndicator(Modifier.fillMaxWidth())
        state.error?.let { ErrorNotice(it) }
        OutlinedTextField(input.name, { onChange(input.copy(name = it)) }, label = { Text("Nombre") },
            modifier = Modifier.fillMaxWidth(), singleLine = true, enabled = enabled)
        OutlinedTextField(input.quantity, { onChange(input.copy(quantity = it)) }, label = { Text("Cantidad") },
            modifier = Modifier.fillMaxWidth(), singleLine = true, enabled = enabled,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
        ChipGroup("Unidad") {
            Catalog.units.forEach { value -> FilterChip(input.unit == value,
                { onChange(input.copy(unit = value)) }, { Text(value) }, enabled = enabled) }
        }
        ChipGroup("Categoría") {
            Catalog.categories.forEach { value -> FilterChip(input.categoryId == value.id,
                { onChange(input.copy(categoryId = value.id)) }, { Text(value.name) }, enabled = enabled) }
        }
        ChipGroup("Ubicación") {
            Catalog.locations.forEach { value -> FilterChip(input.location == value,
                { onChange(input.copy(location = value)) }, { Text(value) }, enabled = enabled) }
        }
        DateField("Fecha de ingreso", input.entryDate, enabled) { picking = "entry" }
        DateField("Fecha de vencimiento", input.expirationDate, enabled) { picking = "expiry" }
        ChipGroup("Vence en") {
            listOf(1L to "1 día", 3L to "3 días", 7L to "1 semana", 30L to "1 mes").forEach { (days, label) ->
                AssistChip(onClick = { onExpiresIn(days) }, label = { Text(label) }, enabled = enabled)
            }
        }
        Button(onClick = onSave, enabled = enabled && !state.saved, modifier = Modifier.fillMaxWidth()) {
            Text(if (state.saving) "Guardando…" else "Guardar alimento")
        }
    }
    picking?.let { which ->
        val current = if (which == "entry") input.entryDate else input.expirationDate
        DatePickerFor(current, onDismiss = { picking = null }) { date ->
            onChange(if (which == "entry") input.copy(entryDate = date.toString()) else input.copy(expirationDate = date.toString()))
            picking = null
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ChipGroup(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(title, style = MaterialTheme.typography.titleSmall)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { content() }
    }
}

/** Campo de solo lectura que abre el calendario; el valor interno sigue en ISO (AAAA-MM-DD). */
@Composable
private fun DateField(label: String, iso: String, enabled: Boolean, onPick: () -> Unit) {
    val text = runCatching { LocalDate.parse(iso).format(shown) }.getOrDefault(iso)
    Box {
        OutlinedTextField(text, {}, label = { Text(label) }, readOnly = true, enabled = enabled, singleLine = true,
            modifier = Modifier.fillMaxWidth(), trailingIcon = { Icon(Icons.Filled.DateRange, null) })
        // Capa encima del campo: tocar en cualquier parte abre el calendario.
        Box(Modifier.matchParentSize().clickable(enabled = enabled, role = Role.Button,
            onClickLabel = "Elegir fecha", onClick = onPick).semantics { contentDescription = "$label: $text" })
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DatePickerFor(iso: String, onDismiss: () -> Unit, onPicked: (LocalDate) -> Unit) {
    // DatePicker trabaja en milisegundos UTC a medianoche; se convierte a fecha civil sin zona.
    val initial = runCatching { LocalDate.parse(iso) }.getOrDefault(LocalDate.now())
    val picker = rememberDatePickerState(initialSelectedDateMillis = initial.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli())
    DatePickerDialog(onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = {
                picker.selectedDateMillis?.let { onPicked(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                    ?: onDismiss()
            }) { Text("Aceptar") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancelar") } }) {
        DatePicker(picker)
    }
}
