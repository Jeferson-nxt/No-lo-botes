package com.nolobotes.ui.screens

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.nolobotes.R
import kotlinx.coroutines.launch

private data class Page(val icon: Int, val title: String, val text: String)
private val pages = listOf(
    Page(R.drawable.ic_inventory, "Sabe qué tienes en casa",
        "Registra tus alimentos con su fecha de vencimiento. Todo se guarda en tu teléfono y funciona sin Internet."),
    Page(R.drawable.ic_recipes, "Cocina lo que vence antes",
        "Te avisamos 48 y 24 horas antes, y te sugerimos recetas con esos ingredientes."),
    Page(R.drawable.ic_leaf, "Cada alimento cuenta",
        "Registra si lo consumiste, regalaste o desperdiciaste y mira tu avance hacia el ODS 12: consumo responsable."))

/**
 * Primera ejecución (bandera onboarding_completed en DataStore). Pide el permiso de avisos al final.
 * onFinish(null) = el usuario saltó la introducción; se conserva la preferencia de avisos.
 */
@Composable
fun OnboardingScreen(onFinish: (notificationsGranted: Boolean?) -> Unit) {
    val pager = rememberPagerState { pages.size }
    val scope = rememberCoroutineScope()
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { onFinish(it) }
    val last = pager.currentPage == pages.lastIndex
    Column(Modifier.fillMaxSize().safeDrawingPadding().padding(24.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            TextButton(onClick = { onFinish(null) }) { Text("Saltar") }
        }
        HorizontalPager(pager, Modifier.weight(1f)) { index ->
            val page = pages[index]
            Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.size(120.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primaryContainer),
                    contentAlignment = Alignment.Center) {
                    Icon(painterResource(page.icon), null, Modifier.size(56.dp), tint = MaterialTheme.colorScheme.onPrimaryContainer)
                }
                Spacer(Modifier.height(32.dp))
                Text(page.title, style = MaterialTheme.typography.headlineSmall, textAlign = TextAlign.Center)
                Spacer(Modifier.height(12.dp))
                Text(page.text, style = MaterialTheme.typography.bodyLarge, textAlign = TextAlign.Center,
                    color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        Row(Modifier.fillMaxWidth().padding(vertical = 16.dp), horizontalArrangement = Arrangement.Center) {
            repeat(pages.size) { i ->
                Box(Modifier.padding(4.dp).size(if (i == pager.currentPage) 10.dp else 8.dp).clip(CircleShape)
                    .background(if (i == pager.currentPage) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline))
            }
        }
        Button(modifier = Modifier.fillMaxWidth(), onClick = {
            if (!last) scope.launch { pager.animateScrollToPage(pager.currentPage + 1) }
            else if (Build.VERSION.SDK_INT >= 33) permission.launch(Manifest.permission.POST_NOTIFICATIONS)
            else onFinish(true)
        }) { Text(if (last) "Empezar y activar avisos" else "Siguiente") }
    }
}
