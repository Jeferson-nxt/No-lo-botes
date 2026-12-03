package com.nolobotes.ui.screens

import androidx.activity.ComponentActivity
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import com.nolobotes.R
import com.nolobotes.domain.model.AccountSession
import com.nolobotes.domain.model.Profile
import com.nolobotes.ui.components.ErrorNotice
import com.nolobotes.viewmodel.AccountUiState

// Verde de la marca para la cabecera: el mismo en modo claro y oscuro.
private val BrandTop = Color(0xFF237F57)
private val BrandBottom = Color(0xFF0B3D29)
private val BrandLeaf = Color(0xFFD7F5A3)
private val FieldShape = RoundedCornerShape(16.dp)

/** Inicia sesión con la cuenta de la familia o crea una nueva. La contraseña no se conserva al girar el teléfono. */
@Composable
fun SignInScreen(state: AccountUiState, onSignIn: (String, String) -> Unit,
    onFirebaseSignIn: (String, String) -> Unit,
    onRegister: (String, String, String, String) -> Unit, onModeChanged: () -> Unit) {
    var creating by rememberSaveable { mutableStateOf(false) }
    var family by rememberSaveable { mutableStateOf("") }
    var email by rememberSaveable { mutableStateOf("") }
    var profile by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var showPassword by remember { mutableStateOf(false) }
    val submit = { if (creating) onRegister(family, email, password, profile) else onSignIn(email, password) }
    val colors = MaterialTheme.colorScheme
    val light = colors.background.luminance() > 0.5f

    LightStatusBarIcons()
    Column(Modifier.fillMaxSize().background(colors.background).imePadding().verticalScroll(rememberScrollState())) {
        Box(Modifier.fillMaxWidth()) {
            BrandHeader()
            ElevatedCard(Modifier.align(Alignment.TopCenter).padding(top = 236.dp, start = 20.dp, end = 20.dp)
                .widthIn(max = 480.dp).fillMaxWidth(), shape = RoundedCornerShape(28.dp),
                colors = CardDefaults.elevatedCardColors(
                    containerColor = if (light) Color.White else colors.surfaceContainerHigh),
                elevation = CardDefaults.elevatedCardElevation(defaultElevation = 6.dp)) {
                Column(Modifier.padding(24.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(if (creating) "Crea tu cuenta" else "¡Hola de nuevo!",
                            style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                        Text(if (creating) "Una sola cuenta para toda la familia." else "Entra con la cuenta de tu familia.",
                            style = MaterialTheme.typography.bodyMedium, color = colors.onSurfaceVariant)
                    }
                    if (creating) Field(family, { family = it }, "Nombre de la familia", Icons.Filled.Home,
                        KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Next))
                    Field(email, { email = it }, "Correo", Icons.Filled.Email,
                        KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next))
                    Field(password, { password = it }, "Contraseña", Icons.Filled.Lock,
                        KeyboardOptions(keyboardType = KeyboardType.Password,
                            imeAction = if (creating) ImeAction.Next else ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { if (!state.busy) submit() }),
                        visualTransformation = if (showPassword) VisualTransformation.None else PasswordVisualTransformation(),
                        trailingIcon = { TextButton(onClick = { showPassword = !showPassword }) {
                            Text(if (showPassword) "Ocultar" else "Mostrar") } })
                    if (creating) Field(profile, { profile = it }, "Tu nombre", Icons.Filled.Person,
                        KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { if (!state.busy) submit() }),
                        supportingText = "Será el primer perfil. Luego agregas a los demás.")
                    state.error?.let { ErrorNotice(it) }
                    Button(onClick = submit, enabled = !state.busy, shape = FieldShape,
                        modifier = Modifier.fillMaxWidth().height(54.dp)) {
                        if (state.busy) {
                            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp,
                                color = LocalContentColor.current)
                            Spacer(Modifier.width(12.dp))
                        }
                        Text(when { state.busy -> "Un momento…"; creating -> "Crear cuenta"; else -> "Iniciar sesión" },
                            style = MaterialTheme.typography.titleSmall)
                    }
                    if (!creating) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            HorizontalDivider(Modifier.weight(1f), color = colors.surfaceVariant)
                            Text("o", Modifier.padding(horizontal = 12.dp), style = MaterialTheme.typography.labelLarge,
                                color = colors.onSurfaceVariant)
                            HorizontalDivider(Modifier.weight(1f), color = colors.surfaceVariant)
                        }
                        OutlinedButton(onClick = { onFirebaseSignIn(email, password) }, enabled = !state.busy,
                            shape = FieldShape, modifier = Modifier.fillMaxWidth().height(54.dp)) {
                            Image(painterResource(R.drawable.ic_flame), contentDescription = null,
                                modifier = Modifier.size(22.dp))
                            Spacer(Modifier.width(10.dp))
                            Text("Entrar con Firebase", style = MaterialTheme.typography.titleSmall,
                                color = colors.onSurface)
                        }
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically) {
            Text(if (creating) "¿Ya tienes cuenta?" else "¿Primera vez aquí?",
                style = MaterialTheme.typography.bodyMedium, color = colors.onSurfaceVariant)
            TextButton(onClick = { creating = !creating; onModeChanged() }, enabled = !state.busy) {
                Text(if (creating) "Inicia sesión" else "Crea una cuenta", fontWeight = FontWeight.SemiBold)
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = 24.dp).navigationBarsPadding().padding(bottom = 20.dp),
            horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.ic_cloud_done), contentDescription = null,
                Modifier.size(16.dp), tint = colors.onSurfaceVariant)
            Spacer(Modifier.width(6.dp))
            Text("Tu inventario funciona aunque te quedes sin internet.", textAlign = TextAlign.Center,
                style = MaterialTheme.typography.labelMedium, color = colors.onSurfaceVariant)
        }
    }
}

/** Cabecera verde con la hoja y el nombre de la app. Pasa por detrás de la barra de estado. */
@Composable
private fun BrandHeader() {
    Box(Modifier.fillMaxWidth().height(300.dp)
        .clip(RoundedCornerShape(bottomStart = 40.dp, bottomEnd = 40.dp))
        .background(Brush.verticalGradient(listOf(BrandTop, BrandBottom)))) {
        Box(Modifier.align(Alignment.TopEnd).offset(x = 70.dp, y = (-60).dp).size(220.dp)
            .background(Color.White.copy(alpha = 0.07f), CircleShape))
        Box(Modifier.align(Alignment.BottomStart).offset(x = (-50).dp, y = 30.dp).size(150.dp)
            .background(Color.White.copy(alpha = 0.06f), CircleShape))
        Column(Modifier.fillMaxWidth().statusBarsPadding().padding(top = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            Surface(shape = CircleShape, color = Color.White.copy(alpha = 0.16f)) {
                Icon(painterResource(R.drawable.ic_leaf), contentDescription = null,
                    Modifier.padding(16.dp).size(44.dp), tint = BrandLeaf)
            }
            Spacer(Modifier.height(12.dp))
            Text("NoLoBotes", style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold,
                color = Color.White)
            Text("Cuida tus alimentos. No los botes.", style = MaterialTheme.typography.bodyMedium,
                color = Color.White.copy(alpha = 0.85f))
        }
    }
}

@Composable
private fun Field(value: String, onChange: (String) -> Unit, label: String, icon: ImageVector,
    keyboardOptions: KeyboardOptions, keyboardActions: KeyboardActions = KeyboardActions.Default,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    trailingIcon: (@Composable () -> Unit)? = null, supportingText: String? = null) {
    OutlinedTextField(value, onChange, Modifier.fillMaxWidth(), singleLine = true, shape = FieldShape,
        label = { Text(label) }, leadingIcon = { Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary) },
        trailingIcon = trailingIcon, visualTransformation = visualTransformation,
        keyboardOptions = keyboardOptions, keyboardActions = keyboardActions,
        supportingText = supportingText?.let { { Text(it) } })
}

/** Íconos claros en la barra de estado mientras se ve la cabecera verde; al salir se dejan como estaban. */
@Composable
private fun LightStatusBarIcons() {
    val window = (LocalContext.current as? ComponentActivity)?.window ?: return
    val view = LocalView.current
    DisposableEffect(window, view) {
        val controller = WindowCompat.getInsetsController(window, view)
        val before = controller.isAppearanceLightStatusBars
        controller.isAppearanceLightStatusBars = false
        onDispose { controller.isAppearanceLightStatusBars = before }
    }
}

/** «¿Quién eres?»: cada integrante elige su perfil para que quede como autor de lo que haga. */
@Composable
fun ProfilePickerScreen(session: AccountSession, state: AccountUiState, onChoose: (Profile) -> Unit,
    onAdd: (String, () -> Unit) -> Unit, onSignOut: () -> Unit, onDialogClosed: () -> Unit) {
    var adding by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().safeDrawingPadding().verticalScroll(rememberScrollState()).padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(session.family.name, style = MaterialTheme.typography.titleMedium)
        Text("¿Quién eres?", style = MaterialTheme.typography.headlineMedium)
        Text("Así la familia sabe quién registró o usó cada alimento.", style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        session.profiles.forEach { profile ->
            Card(Modifier.fillMaxWidth().clickable { onChoose(profile) }) {
                Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    ProfileInitial(profile)
                    Text(profile.name, style = MaterialTheme.typography.titleLarge)
                }
            }
        }
        OutlinedButton(onClick = { adding = true }, Modifier.fillMaxWidth()) { Text("Agregar integrante") }
        TextButton(onClick = onSignOut, Modifier.fillMaxWidth()) { Text("Cerrar sesión") }
    }
    if (adding) {
        var name by rememberSaveable { mutableStateOf("") }
        val close = { adding = false; onDialogClosed() }
        AlertDialog(onDismissRequest = close, title = { Text("Nuevo integrante") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(name, { name = it }, singleLine = true, label = { Text("Nombre") },
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words))
                    state.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
                }
            },
            confirmButton = { TextButton(onClick = { onAdd(name) { adding = false } }, enabled = !state.busy) { Text("Agregar") } },
            dismissButton = { TextButton(onClick = close, enabled = !state.busy) { Text("Cancelar") } })
    }
}

@Composable
fun ProfileInitial(profile: Profile) {
    Surface(shape = CircleShape, color = MaterialTheme.colorScheme.primaryContainer) {
        Box(Modifier.size(40.dp), contentAlignment = Alignment.Center) {
            Text(profile.initial, style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onPrimaryContainer)
        }
    }
}
