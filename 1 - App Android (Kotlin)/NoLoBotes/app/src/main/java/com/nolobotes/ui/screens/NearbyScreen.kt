package com.nolobotes.ui.screens

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.google.android.gms.maps.model.CameraPosition
import com.google.android.gms.maps.model.LatLng
import com.google.maps.android.compose.*
import com.nolobotes.BuildConfig
import com.nolobotes.R
import com.nolobotes.data.location.PlayServicesLocationProvider
import com.nolobotes.domain.model.*
import com.nolobotes.ui.components.*
import com.nolobotes.viewmodel.NearbyUiState
import org.osmdroid.config.Configuration
import org.osmdroid.tileprovider.tilesource.TileSourceFactory
import org.osmdroid.views.CustomZoomButtonsController
import org.osmdroid.views.MapView
import org.osmdroid.views.overlay.Marker
import java.io.File
import org.osmdroid.util.GeoPoint as OsmPoint

data class NearbyActions(
    val onAccept: () -> Unit, val onDecline: () -> Unit, val onPermissionResult: (Boolean) -> Unit,
    val onLocate: () -> Unit, val onRadius: (SearchRadius) -> Unit, val onKind: (DonationKind) -> Unit,
    val onQuery: (String) -> Unit, val onRetry: () -> Unit, val onNoticeShown: () -> Unit)

/** Trujillo: el mapa parte de aquí mientras no haya ubicación del usuario. */
private val TRUJILLO = GeoPoint(-8.1116, -79.0288)
/** Más lejos que esto, el usuario está fuera de la zona que cubre el catálogo. */
private const val OUTSIDE_COVERAGE_METERS = 50_000.0
private val CardShape = RoundedCornerShape(20.dp)

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun NearbyScreen(state: NearbyUiState, actions: NearbyActions) {
    val context = LocalContext.current
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        actions.onPermissionResult(result.values.any { it })
    }
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(state.notice) { state.notice?.let { snackbar.showSnackbar(it); actions.onNoticeShown() } }

    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("Antes de botarlo, dónalo", style = MaterialTheme.typography.headlineSmall,
                        fontWeight = FontWeight.Bold)
                    Text("Lugares de Trujillo que reciben alimentos en buen estado.",
                        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            if (state.loading) item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
            state.error?.let { item { ErrorNotice(it, actions.onRetry) } }

            // El aviso de privacidad va antes que cualquier permiso: el usuario decide con la información delante.
            if (!state.consent) item {
                // Aceptar guarda la decisión y pide el permiso en el mismo gesto: una sola acción del usuario.
                PrivacyCard(onAccept = {
                    actions.onAccept()
                    permission.launch(PlayServicesLocationProvider.PERMISSIONS)
                }, onDecline = actions.onDecline)
            }
            if (state.consent && state.needsPermission) item {
                PermissionCard { permission.launch(PlayServicesLocationProvider.PERMISSIONS) }
            }
            if (state.consent && !state.needsPermission) item { LocationStatus(state, actions.onLocate) }

            item { MapCard(state) }

            item {
                OutlinedTextField(state.query, actions.onQuery, Modifier.fillMaxWidth(), singleLine = true,
                    shape = RoundedCornerShape(16.dp), placeholder = { Text("Buscar lugar, distrito o alimento") },
                    leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
                    trailingIcon = if (state.query.isEmpty()) null else {
                        { IconButton({ actions.onQuery("") }) { Icon(Icons.Filled.Clear, "Borrar búsqueda") } }
                    })
            }
            item {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    ChipRow("Distancia") {
                        SearchRadius.entries.forEach { radius ->
                            FilterChip(state.radius == radius, { actions.onRadius(radius) }, { Text(radius.label) },
                                // Sin ubicación no hay desde dónde medir el radio.
                                enabled = state.origin != null || radius == SearchRadius.TODOS,
                                shape = RoundedCornerShape(50))
                        }
                    }
                    ChipRow("Tipo") {
                        DonationKind.entries.forEach { kind ->
                            FilterChip(kind in state.kinds, { actions.onKind(kind) }, { Text(kind.label) },
                                leadingIcon = { Icon(kindIcon(kind), null, Modifier.size(18.dp)) },
                                shape = RoundedCornerShape(50))
                        }
                    }
                }
            }
            if (state.outsideRadius) item { OutsideRadiusCard(state) { actions.onRadius(SearchRadius.TODOS) } }
            if (!state.loading && state.points.isEmpty()) item {
                EmptyNotice("Ningún punto con esos filtros",
                    if (state.hiddenByRadius) "Prueba con un radio mayor o quita los filtros de tipo."
                    else "Prueba con otra búsqueda o quita los filtros de tipo.")
            }
            if (state.points.isNotEmpty()) item {
                Text(if (state.points.size == 1) "1 punto" else "${state.points.size} puntos",
                    style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            }
            items(state.points, key = { it.point.id }) { near -> PointCard(near) { openInMaps(context, near.point) } }
            item {
                Text("Los horarios son de referencia y aún no están confirmados por el equipo: conviene llamar " +
                    "antes de ir. Los alimentos vencidos no se donan.",
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter))
    }
}

@Composable
private fun ChipRow(label: String, chips: @Composable RowScope.() -> Unit) {
    Text(label, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp), content = chips)
}

@Composable
private fun kindIcon(kind: DonationKind): Painter = when (kind) {
    DonationKind.BANCO -> rememberVectorPainter(Icons.Filled.Favorite)
    DonationKind.COMEDOR -> painterResource(R.drawable.ic_recipes)
    DonationKind.PARROQUIA -> rememberVectorPainter(Icons.Filled.Home)
    DonationKind.MERCADO -> rememberVectorPainter(Icons.Filled.ShoppingCart)
    DonationKind.COMPOSTAJE -> painterResource(R.drawable.ic_leaf)
    DonationKind.ACOPIO -> painterResource(R.drawable.ic_inventory)
}

@Composable
private fun PrivacyCard(onAccept: () -> Unit, onDecline: () -> Unit) {
    Card(shape = CardShape, colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.secondaryContainer)) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(painterResource(R.drawable.ic_map), null, tint = MaterialTheme.colorScheme.primary)
                Text("¿Usamos tu ubicación?", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            }
            Text("Sirve para ordenar los puntos por cercanía y mostrarte dónde estás en el mapa.\n\n" +
                "- Tu ubicación se queda en este teléfono: no se guarda ni se envía al servidor NoLoBotes.\n" +
                "- Se pide solo mientras esta pantalla está abierta, con precisión aproximada.\n" +
                "- Puedes desactivarla cuando quieras en Ajustes, Ubicación y privacidad.\n\n" +
                "Sin ubicación la pantalla igual funciona: verás todos los puntos, sin distancias.",
                style = MaterialTheme.typography.bodyMedium)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onAccept) { Text("Usar mi ubicación") }
                TextButton(onDecline) { Text("Seguir sin ubicación") }
            }
        }
    }
}

@Composable
private fun PermissionCard(onAsk: () -> Unit) {
    Card(shape = CardShape, colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh)) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Falta el permiso de Android", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
            Text("Activaste la ubicación en la app, pero Android todavía no la permite. Si ya lo negaste antes, " +
                "actívalo en Ajustes del sistema, Aplicaciones, NoLoBotes, Permisos.",
                style = MaterialTheme.typography.bodyMedium)
            Button(onAsk) { Text("Conceder permiso") }
        }
    }
}

@Composable
private fun LocationStatus(state: NearbyUiState, onLocate: () -> Unit) {
    val located = state.origin != null && !state.locating
    Surface(shape = RoundedCornerShape(50),
        color = if (located) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceContainerHigh) {
        Row(Modifier.fillMaxWidth().padding(start = 14.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (state.locating) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
            else Icon(painterResource(R.drawable.ic_map), null, Modifier.size(18.dp),
                tint = if (located) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant)
            val text = when {
                state.locating -> "Buscando tu ubicación…"
                state.origin == null -> "Sin ubicación: se muestran todos los puntos."
                state.accuracyMeters != null -> "Ubicación aproximada (${state.accuracyMeters.toInt()} m), solo en este teléfono."
                else -> "Ubicación obtenida, solo en este teléfono."
            }
            Text(text, Modifier.weight(1f), style = MaterialTheme.typography.bodySmall)
            TextButton(onClick = onLocate, enabled = !state.locating) { Text("Actualizar") }
        }
    }
}

/** Ningún punto entra en el radio: se explica y se muestran los más cercanos en vez de una lista vacía. */
@Composable
private fun OutsideRadiusCard(state: NearbyUiState, onShowAll: () -> Unit) {
    val nearest = state.points.firstOrNull()?.distanceMeters
    val far = nearest != null && nearest > OUTSIDE_COVERAGE_METERS
    Card(shape = CardShape, colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.tertiaryContainer)) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(if (far) "Estás fuera de Trujillo" else "Nada a menos de ${state.radius.label}",
                style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.onTertiaryContainer)
            Text(if (far) "Por ahora el catálogo cubre Trujillo (La Libertad). El punto más cercano está a " +
                    "${Geo.formatDistance(nearest!!)}. Igual te mostramos los más cercanos."
                else "Te mostramos los ${state.points.size} puntos más cercanos, aunque estén más lejos.",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onTertiaryContainer)
            TextButton(onShowAll, contentPadding = PaddingValues(0.dp)) { Text("Ver todos los puntos") }
        }
    }
}

@Composable
private fun MapCard(state: NearbyUiState) {
    // El mapa se centra en el usuario solo si está dentro de la zona del catálogo; si no, en Trujillo.
    val nearest = state.points.firstOrNull()?.distanceMeters
    val onUser = state.origin != null && nearest != null && nearest <= OUTSIDE_COVERAGE_METERS
    val center = if (onUser) state.origin!! else TRUJILLO
    val zoom = if (onUser) 13.5 else 12.5
    Box(Modifier.fillMaxWidth().height(260.dp).clip(CardShape)) {
        if (BuildConfig.MAPS_KEY_SET) GoogleMapView(state, center, zoom) else OsmMapView(state, center, zoom)
        Surface(Modifier.align(Alignment.TopStart).padding(10.dp), shape = RoundedCornerShape(50),
            color = MaterialTheme.colorScheme.surface.copy(alpha = 0.92f), shadowElevation = 2.dp) {
            Text(if (state.points.size == 1) "1 punto" else "${state.points.size} puntos",
                Modifier.padding(horizontal = 12.dp, vertical = 6.dp), style = MaterialTheme.typography.labelLarge)
        }
        if (!BuildConfig.MAPS_KEY_SET) Text("© OpenStreetMap", Modifier.align(Alignment.BottomEnd)
            .clip(RoundedCornerShape(topStart = 8.dp)).background(Color.White.copy(alpha = 0.8f)).padding(horizontal = 6.dp, vertical = 2.dp),
            style = MaterialTheme.typography.labelSmall, color = Color(0xFF333333))
    }
}

/** Mapa de Google: solo cuando hay MAPS_API_KEY en local.properties. */
@Composable
private fun GoogleMapView(state: NearbyUiState, center: GeoPoint, zoom: Double) {
    val target = LatLng(center.latitude, center.longitude)
    val camera = rememberCameraPositionState { position = CameraPosition.fromLatLngZoom(target, zoom.toFloat()) }
    LaunchedEffect(target, zoom) { camera.position = CameraPosition.fromLatLngZoom(target, zoom.toFloat()) }
    GoogleMap(
        modifier = Modifier.fillMaxSize(),
        cameraPositionState = camera,
        // El punto azul solo aparece con permiso concedido; Maps lo exige y es coherente con el aviso.
        properties = MapProperties(isMyLocationEnabled = state.origin != null),
        uiSettings = MapUiSettings(zoomControlsEnabled = false, myLocationButtonEnabled = false)
    ) {
        state.points.forEach { near ->
            Marker(
                state = rememberUpdatedMarkerState(
                    position = LatLng(near.point.position.latitude, near.point.position.longitude)),
                title = near.point.name,
                snippet = listOfNotNull(near.point.kind.label, near.distanceLabel).joinToString(" - "))
        }
    }
}

/** Mapa de OpenStreetMap: no necesita clave. Los mosaicos se guardan en la caché de la app. */
@Composable
private fun OsmMapView(state: NearbyUiState, center: GeoPoint, zoom: Double) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val map = remember {
        Configuration.getInstance().apply {
            userAgentValue = BuildConfig.APPLICATION_ID
            osmdroidBasePath = File(context.cacheDir, "osmdroid")
            osmdroidTileCache = File(context.cacheDir, "osmdroid/tiles")
        }
        MapView(context).apply {
            setTileSource(TileSourceFactory.MAPNIK)
            setMultiTouchControls(true)
            isTilesScaledToDpi = true
            zoomController.setVisibility(CustomZoomButtonsController.Visibility.NEVER)
            // Arrastrar el mapa lo mueve a él, no a la lista que lo contiene.
            setOnTouchListener { v, _ -> v.parent?.requestDisallowInterceptTouchEvent(true); false }
        }
    }
    DisposableEffect(lifecycle, map) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> map.onResume()
                Lifecycle.Event.ON_PAUSE -> map.onPause()
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        map.onResume()
        onDispose { lifecycle.removeObserver(observer); map.onPause(); map.onDetach() }
    }
    LaunchedEffect(center, zoom) {
        map.controller.setZoom(zoom)
        map.controller.setCenter(OsmPoint(center.latitude, center.longitude))
    }
    val pin = remember { ContextCompat.getDrawable(context, R.drawable.ic_pin) }
    val me = remember { ContextCompat.getDrawable(context, R.drawable.ic_me) }
    AndroidView({ map }, Modifier.fillMaxSize()) { view ->
        view.overlays.clear()
        state.points.forEach { near ->
            view.overlays.add(Marker(view).apply {
                position = OsmPoint(near.point.position.latitude, near.point.position.longitude)
                title = near.point.name
                snippet = listOfNotNull(near.point.kind.label, near.distanceLabel).joinToString(" · ")
                icon = pin
                setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_BOTTOM)
            })
        }
        state.origin?.let { origin ->
            view.overlays.add(Marker(view).apply {
                position = OsmPoint(origin.latitude, origin.longitude)
                title = "Estás aquí"
                icon = me
                setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_CENTER)
            })
        }
        view.invalidate()
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PointCard(near: NearbyPoint, onDirections: () -> Unit) {
    val point = near.point
    val colors = MaterialTheme.colorScheme
    ElevatedCard(Modifier.fillMaxWidth(), shape = CardShape,
        colors = CardDefaults.elevatedCardColors(containerColor = colors.surfaceContainerLow)) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Surface(shape = CircleShape, color = colors.primaryContainer) {
                    Icon(kindIcon(point.kind), null, Modifier.padding(10.dp).size(22.dp), tint = colors.onPrimaryContainer)
                }
                Column(Modifier.weight(1f)) {
                    Text(point.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    Text("${point.kind.label} · ${point.district}", style = MaterialTheme.typography.bodySmall,
                        color = colors.onSurfaceVariant)
                }
                near.distanceLabel?.let {
                    Surface(shape = RoundedCornerShape(50), color = colors.primary) {
                        Text(it, Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                            style = MaterialTheme.typography.labelLarge, color = colors.onPrimary)
                    }
                }
            }
            Detail(painterResource(R.drawable.ic_map), point.address)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Detail(rememberVectorPainter(Icons.Filled.DateRange), point.schedule, Modifier.weight(1f, fill = false))
                if (!point.verified) {
                    Spacer(Modifier.width(8.dp))
                    Surface(shape = RoundedCornerShape(50), color = colors.tertiaryContainer) {
                        Text("Por confirmar", Modifier.padding(horizontal = 8.dp, vertical = 2.dp),
                            style = MaterialTheme.typography.labelSmall, color = colors.onTertiaryContainer)
                    }
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                point.accepts.forEach { food ->
                    Surface(shape = RoundedCornerShape(50), color = colors.secondaryContainer) {
                        Text(food, Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                            style = MaterialTheme.typography.labelMedium, color = colors.onSecondaryContainer)
                    }
                }
            }
            FilledTonalButton(onClick = onDirections, Modifier.fillMaxWidth()) {
                Icon(painterResource(R.drawable.ic_directions), null, Modifier.size(18.dp))
                Spacer(Modifier.width(8.dp))
                Text("Cómo llegar")
            }
        }
    }
}

@Composable
private fun Detail(icon: Painter, text: String, modifier: Modifier = Modifier) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(icon, null, Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(text, style = MaterialTheme.typography.bodyMedium)
    }
}

/** Abre el punto en Google Maps (o en el mapa que haya). Solo viaja el destino, nunca dónde está el usuario. */
private fun openInMaps(context: Context, point: DonationPoint) {
    val label = Uri.encode(point.name)
    val coords = "${point.position.latitude},${point.position.longitude}"
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("geo:$coords?q=$coords($label)")))
    } catch (_: ActivityNotFoundException) {
        context.startActivity(Intent(Intent.ACTION_VIEW,
            Uri.parse("https://www.google.com/maps/search/?api=1&query=$coords")))
    }
}
