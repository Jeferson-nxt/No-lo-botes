package com.nolobotes.ui.theme

import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

// Paleta Material 3: verde (consumo responsable), ámbar para "vence pronto" y rojo de error para vencidos.
private val Light = lightColorScheme(
    primary = Color(0xFF1B6B4A), onPrimary = Color.White,
    primaryContainer = Color(0xFFA6F2C8), onPrimaryContainer = Color(0xFF002113),
    secondary = Color(0xFF4E6355), onSecondary = Color.White,
    secondaryContainer = Color(0xFFD0E8D6), onSecondaryContainer = Color(0xFF0B1F14),
    tertiary = Color(0xFF8A5100), onTertiary = Color.White,
    tertiaryContainer = Color(0xFFFFDCBE), onTertiaryContainer = Color(0xFF2C1600),
    error = Color(0xFFBA1A1A), errorContainer = Color(0xFFFFDAD6), onErrorContainer = Color(0xFF410002),
    background = Color(0xFFF6FBF4), onBackground = Color(0xFF171D19),
    surface = Color(0xFFF6FBF4), onSurface = Color(0xFF171D19),
    surfaceVariant = Color(0xFFDBE5DC), onSurfaceVariant = Color(0xFF404943),
    surfaceContainer = Color(0xFFEAEFE9), surfaceContainerHigh = Color(0xFFE4EAE3),
    surfaceContainerLow = Color(0xFFF0F5EE), outline = Color(0xFF707972))
private val Dark = darkColorScheme(
    primary = Color(0xFF8BD6AD), onPrimary = Color(0xFF003823),
    primaryContainer = Color(0xFF005235), onPrimaryContainer = Color(0xFFA6F2C8),
    secondary = Color(0xFFB4CCBB), onSecondary = Color(0xFF203528),
    secondaryContainer = Color(0xFF364B3E), onSecondaryContainer = Color(0xFFD0E8D6),
    tertiary = Color(0xFFFFB870), onTertiary = Color(0xFF4A2800),
    tertiaryContainer = Color(0xFF693C00), onTertiaryContainer = Color(0xFFFFDCBE),
    error = Color(0xFFFFB4AB), errorContainer = Color(0xFF93000A), onErrorContainer = Color(0xFFFFDAD6),
    background = Color(0xFF0F1511), onBackground = Color(0xFFDEE4DD),
    surface = Color(0xFF0F1511), onSurface = Color(0xFFDEE4DD),
    surfaceVariant = Color(0xFF404943), onSurfaceVariant = Color(0xFFBFC9C0),
    surfaceContainer = Color(0xFF1B211D), surfaceContainerHigh = Color(0xFF252B27),
    surfaceContainerLow = Color(0xFF171D19), outline = Color(0xFF8A938B))
@Composable
fun NoLoBotesTheme(dark: Boolean, content: @Composable () -> Unit) {
    // Íconos de las barras del sistema según el tema de la app (no el del teléfono): legibles en modo oscuro.
    val activity = LocalContext.current as? ComponentActivity
    DisposableEffect(activity, dark) {
        val transparente = android.graphics.Color.TRANSPARENT
        val estilo = if (dark) SystemBarStyle.dark(transparente) else SystemBarStyle.light(transparente, transparente)
        activity?.enableEdgeToEdge(estilo, estilo)
        onDispose { }
    }
    MaterialTheme(colorScheme = if (dark) Dark else Light, content = content)
}
