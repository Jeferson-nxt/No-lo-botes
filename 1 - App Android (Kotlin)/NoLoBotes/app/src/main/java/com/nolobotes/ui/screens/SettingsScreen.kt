package com.nolobotes.ui.screens

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.nolobotes.data.remote.ServerAddress
import com.nolobotes.BuildConfig
import com.nolobotes.data.location.PlayServicesLocationProvider
import com.nolobotes.domain.model.InventorySort
import com.nolobotes.domain.model.ServerProbe
import com.nolobotes.domain.repository.ServiceCheck
import com.nolobotes.ui.components.*
import com.nolobotes.viewmodel.SettingsUiState

data class SettingsActions(
    val onDark: (Boolean) -> Unit, val onSort: (InventorySort) -> Unit, val onTip: (Boolean) -> Unit,
    val onNotifications: (Boolean) -> Unit, val onAlert48: (Boolean) -> Unit, val onAlert24: (Boolean) -> Unit,
    val onTestAlert: () -> Unit, val onPermissionDenied: () -> Unit, val onCheckService: () -> Unit,
    val onCheckServer: (ServerProbe) -> Unit, val onLocationConsent: (Boolean) -> Unit,
    val onRestartOnboarding: () -> Unit, val onRetry: () -> Unit, val onMessageShown: () -> Unit)

/** Cuenta familiar en Ajustes. [pending]: cambios que todavía no llegaron al servidor. */
data class AccountPanel(val family: String, val email: String, val profile: String, val pending: Int,
    val onSwitchProfile: () -> Unit, val onSignOut: () -> Unit)

/** Evidencia de una solicitud real: método, endpoint, código HTTP, milisegundos y mensaje. */
private fun ServiceCheck.describe() =
    "$method /$endpoint\nCódigo: ${httpCode ?: "sin respuesta"} · $millis ms\n$message"

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SettingsScreen(state: SettingsUiState, account: AccountPanel, actions: SettingsActions) {
    var confirmSignOut by remember { mutableStateOf(false) }
    if (confirmSignOut) AlertDialog(onDismissRequest = { confirmSignOut = false },
        title = { Text("¿Cerrar sesión?") },
        text = { Text(if (account.pending > 0)
            "Hay ${account.pending} cambios sin subir al servidor y se perderán. Sincroniza primero si quieres conservarlos."
            else "Tu inventario sigue guardado en la cuenta de la familia. En este teléfono se borrará hasta que vuelvas a entrar.") },
        confirmButton = { TextButton(onClick = { confirmSignOut = false; account.onSignOut() }) { Text("Cerrar sesión") } },
        dismissButton = { TextButton(onClick = { confirmSignOut = false }) { Text("Cancelar") } })
    val enabled = !state.loading && !state.busy
    val context = LocalContext.current
    fun granted() = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
    // El permiso es asunto de la pantalla; la preferencia se guarda en DataStore vía ViewModel.
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) actions.onNotifications(true) else { actions.onNotifications(false); actions.onPermissionDenied() }
    }
    // Ubicación: el interruptor guarda la decisión del usuario; el permiso de Android se pide aparte.
    fun locationGranted() = PlayServicesLocationProvider.PERMISSIONS.any {
        ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
    }
    val locationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { }
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(state.message) { state.message?.let { snackbar.showSnackbar(it); actions.onMessageShown() } }
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("A tu manera", style = MaterialTheme.typography.headlineSmall)
            if (state.loading || state.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
            state.error?.let { ErrorNotice(it, actions.onRetry) }

            SectionTitle("Cuenta familiar")
            Text(account.family, style = MaterialTheme.typography.bodyLarge)
            Text("${account.email} · estás como ${account.profile}", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = account.onSwitchProfile) { Text("Cambiar de perfil") }
                TextButton(onClick = { confirmSignOut = true }) { Text("Cerrar sesión") }
            }
            HorizontalDivider()

            SectionTitle("Avisos de vencimiento")
            SwitchRow("Avisarme cada mañana", "Revisa tu inventario a las 9:00 aprox.",
                state.settings.notificationsEnabled, enabled) { on ->
                if (on && Build.VERSION.SDK_INT >= 33 && !granted()) permission.launch(Manifest.permission.POST_NOTIFICATIONS)
                else actions.onNotifications(on)
            }
            if (state.settings.notificationsEnabled && !granted()) {
                InfoBanner("Los avisos están activados pero Android no tiene permiso para mostrarlos.")
                TextButton(onClick = { permission.launch(Manifest.permission.POST_NOTIFICATIONS) }) { Text("Conceder permiso") }
            }
            SwitchRow("48 horas antes", null, state.settings.alert48h, enabled && state.settings.notificationsEnabled, actions.onAlert48)
            SwitchRow("24 horas antes", null, state.settings.alert24h, enabled && state.settings.notificationsEnabled, actions.onAlert24)
            OutlinedButton(onClick = actions.onTestAlert, enabled = granted()) { Text("Probar aviso ahora") }
            HorizontalDivider()

            SectionTitle("Inventario")
            InventorySort.entries.forEach { sort ->
                Row(Modifier.fillMaxWidth().selectable(state.settings.sort == sort, enabled = enabled,
                    role = Role.RadioButton) { actions.onSort(sort) }.padding(vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    RadioButton(state.settings.sort == sort, onClick = null, enabled = enabled)
                    Spacer(Modifier.width(8.dp))
                    Text(if (sort == InventorySort.EXPIRATION) "Vencimiento más cercano" else "Nombre del alimento")
                }
            }
            SwitchRow("Mostrar consejo de bienvenida", "Guardado con SharedPreferences.", state.settings.showWelcomeTip, enabled, actions.onTip)
            HorizontalDivider()

            SectionTitle("Apariencia")
            SwitchRow("Tema oscuro", null, state.settings.darkTheme, enabled, actions.onDark)
            HorizontalDivider()

            SectionTitle("Ubicación y privacidad")
            SwitchRow("Usar mi ubicación en Cerca",
                "Ordena los puntos de donación por cercanía y te ubica en el mapa.",
                state.settings.locationConsent, enabled, actions.onLocationConsent)
            Text("Tu ubicación se usa solo mientras la pantalla Cerca está abierta y se queda en este teléfono: " +
                "no se guarda en la base de datos ni se envía al servidor NoLoBotes. Al apagar este interruptor la " +
                "app deja de pedírsela a Android.", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (state.settings.locationConsent && !locationGranted()) {
                InfoBanner("La ubicación está activada en la app, pero Android todavía no da el permiso.")
                TextButton(onClick = { locationPermission.launch(PlayServicesLocationProvider.PERMISSIONS) }) {
                    Text("Conceder permiso de ubicación")
                }
            }
            HorizontalDivider()

            SectionTitle("Servicio de recetas (API REST)")
            Text("GET ${BuildConfig.RECIPES_BASE_URL}filter.php?i=…", style = MaterialTheme.typography.bodySmall)
            OutlinedButton(onClick = actions.onCheckService, enabled = !state.checkingService) {
                Text(if (state.checkingService) "Consultando…" else "Probar conexión")
            }
            state.serviceCheck?.let { InfoBanner(it.describe()) }
            HorizontalDivider()

            SectionTitle("Servidor NoLoBotes (respaldo del inventario)")
            Text("${ServerAddress.resolve(BuildConfig.SERVER_BASE_URL)} · Node.js + Express + PostgreSQL", style = MaterialTheme.typography.bodySmall)
            OutlinedButton(onClick = { actions.onCheckServer(ServerProbe.ESTADO) }, enabled = state.checkingServer == null) {
                Text(if (state.checkingServer == ServerProbe.ESTADO) "Consultando…" else ServerProbe.ESTADO.label)
            }
            // Escenarios de error de la API, para la demostración; solo en la versión de desarrollo.
            if (BuildConfig.DEBUG) {
                Text("Probar cómo responde la app ante errores:", style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(ServerProbe.ID_INEXISTENTE, ServerProbe.DATOS_INVALIDOS, ServerProbe.RESPUESTA_LENTA).forEach { probe ->
                        AssistChip(onClick = { actions.onCheckServer(probe) }, enabled = state.checkingServer == null,
                            label = { Text(probe.label) })
                    }
                }
            }
            if (state.checkingServer != null) LinearProgressIndicator(Modifier.fillMaxWidth())
            state.serverCheck?.let { InfoBanner(it.describe()) }
            HorizontalDivider()

            SectionTitle("Acerca de")
            Text("Versión ${BuildConfig.VERSION_NAME}. Tu inventario se guarda primero en este teléfono (Room/SQLite) y " +
                "funciona sin Internet; cuando hay conexión se respalda en el servidor NoLoBotes.",
                style = MaterialTheme.typography.bodyMedium)
            TextButton(onClick = actions.onRestartOnboarding, enabled = enabled) { Text("Ver la introducción otra vez") }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter))
    }
}

@Composable
private fun SwitchRow(title: String, detail: String?, checked: Boolean, enabled: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().toggleable(checked, enabled = enabled, role = Role.Switch, onValueChange = onChange)
        .padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            detail?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
        Switch(checked, onCheckedChange = null, enabled = enabled)
    }
}
