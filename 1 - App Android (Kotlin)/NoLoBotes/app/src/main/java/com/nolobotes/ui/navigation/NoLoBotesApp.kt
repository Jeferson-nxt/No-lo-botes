package com.nolobotes.ui.navigation

import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import androidx.navigation.NavHostController
import androidx.navigation.NavType
import androidx.navigation.compose.*
import androidx.navigation.navArgument
import com.nolobotes.AppContainer
import com.nolobotes.R
import com.nolobotes.domain.model.AccountState
import com.nolobotes.ui.screens.*
import com.nolobotes.ui.theme.NoLoBotesTheme
import com.nolobotes.viewmodel.*

private data class Tab(val route: String, val label: String, val icon: @Composable () -> Painter)
private val tabs = listOf(
    Tab("inventory", "Inventario") { painterResource(R.drawable.ic_inventory) },
    Tab("recipes", "Recetas") { painterResource(R.drawable.ic_recipes) },
    Tab("impact", "Impacto") { painterResource(R.drawable.ic_leaf) },
    Tab("nearby", "Cerca") { painterResource(R.drawable.ic_map) },
    Tab("settings", "Ajustes") { rememberVectorPainter(Icons.Filled.Settings) })

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NoLoBotesApp(container: AppContainer) {
    val settingsVM: SettingsViewModel = viewModel(factory = viewModelFactory {
        initializer { SettingsViewModel(container.settingsRepository, container.alertScheduler, container.recipeRepository,
            container.syncRepository) }
    })
    val settings by settingsVM.uiState.collectAsStateWithLifecycle()
    NoLoBotesTheme(settings.settings.darkTheme) {
        // Se espera a DataStore para no mostrar la introducción un instante a quien ya la vio.
        if (settings.loading) {
            Surface(Modifier.fillMaxSize()) { Box(contentAlignment = Alignment.Center) { CircularProgressIndicator() } }
            return@NoLoBotesTheme
        }
        if (!settings.settings.onboardingCompleted) {
            Surface(Modifier.fillMaxSize()) { OnboardingScreen(settingsVM::finishOnboarding) }
            return@NoLoBotesTheme
        }
        // Sin sesión se pide el ingreso; sin perfil, quién es. El inventario solo se abre con ambos.
        val account by container.accountRepository.state.collectAsStateWithLifecycle()
        val accountVM: AccountViewModel = viewModel(factory = viewModelFactory {
            initializer { AccountViewModel(container.accountRepository) }
        })
        val accountUi by accountVM.uiState.collectAsStateWithLifecycle()
        when (val current = account) {
            AccountState.Loading ->
                Surface(Modifier.fillMaxSize()) { Box(contentAlignment = Alignment.Center) { CircularProgressIndicator() } }
            AccountState.SignedOut -> Surface(Modifier.fillMaxSize()) {
                SignInScreen(accountUi, accountVM::signIn, accountVM::signInWithFirebase, accountVM::register,
                    accountVM::clearError)
            }
            is AccountState.ChooseProfile -> Surface(Modifier.fillMaxSize()) {
                ProfilePickerScreen(current.session, accountUi, accountVM::choose, accountVM::addProfile,
                    accountVM::signOut, accountVM::clearError)
            }
            is AccountState.Ready -> MainScaffold(container, settingsVM, settings, accountVM, current)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MainScaffold(container: AppContainer, settingsVM: SettingsViewModel, settings: SettingsUiState,
    accountVM: AccountViewModel, account: AccountState.Ready) {
    val nav = rememberNavController()
    val syncStatus by container.syncRepository.status.collectAsStateWithLifecycle()
    val entry by nav.currentBackStackEntryAsState()
    val route = entry?.destination?.route.orEmpty()
    val inTab = tabs.any { route.startsWith(it.route) }
    val title = when {
        route.startsWith("food") -> if (entry?.arguments?.getString("foodId").isNullOrBlank()) "Registrar alimento" else "Editar alimento"
        route.startsWith("recipe/") -> "Receta"
        else -> stringResource(R.string.app_name)
    }
    Scaffold(
        topBar = {
            TopAppBar(title = { Text(title) }, navigationIcon = {
                if (!inTab) IconButton(onClick = { nav.popBackStack() }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Volver")
                }
            }, actions = {
                if (inTab) TextButton(onClick = accountVM::switchProfile) { Text(account.profile.name) }
            })
        },
        bottomBar = {
            if (inTab) NavigationBar {
                tabs.forEach { tab ->
                    NavigationBarItem(selected = route.startsWith(tab.route), icon = { Icon(tab.icon(), null) },
                        label = { Text(tab.label) }, onClick = { nav.goToTab(tab.route) })
                }
            }
        }) { padding ->
        NavHost(navController = nav, startDestination = "inventory", modifier = Modifier.padding(padding)) {
            composable("inventory") {
                val vm: InventoryViewModel = viewModel(factory = viewModelFactory {
                    initializer { InventoryViewModel(container.inventoryRepository, container.settingsRepository, container.syncRepository) }
                })
                val state by vm.uiState.collectAsStateWithLifecycle()
                InventoryScreen(state, settings.settings.showWelcomeTip, InventoryActions(
                    onQuery = vm::search, onToggleUrgent = vm::toggleUrgent, onLocation = vm::selectLocation,
                    onAdd = { nav.navigate("food") }, onEdit = { nav.navigate("food?foodId=$it") },
                    onRecipes = { nav.navigate("recipes?ingredient=${Uri.encode(it)}") },
                    onOpenRetire = vm::openRetire, onRetireChange = { q, o -> vm.changeRetire(q, o) },
                    onRetireConfirm = vm::confirmRetire, onRetireDismiss = vm::dismissRetire,
                    onSync = vm::syncNow, onAskDelete = vm::askDelete, onDeleteConfirm = vm::confirmDelete,
                    onDeleteDismiss = vm::dismissDelete, onRetry = vm::retry, onDismissTip = { settingsVM.tip(false) }, onMessageShown = vm::messageShown))
            }
            composable("food?foodId={foodId}", arguments = listOf(navArgument("foodId") {
                type = NavType.StringType; defaultValue = ""
            })) {
                val vm: FoodFormViewModel = viewModel(factory = viewModelFactory {
                    initializer { FoodFormViewModel(container.inventoryRepository, container.syncRepository, createSavedStateHandle()) }
                })
                val state by vm.uiState.collectAsStateWithLifecycle()
                BackHandler(enabled = state.saving) { /* Evita cancelar una escritura en curso. */ }
                LaunchedEffect(state.saved) { if (state.saved) nav.popBackStack() }
                FoodFormScreen(state, vm::change, vm::expiresIn, vm::save)
            }
            composable("recipes?ingredient={ingredient}", arguments = listOf(navArgument("ingredient") {
                type = NavType.StringType; defaultValue = ""
            })) {
                val vm: RecipesViewModel = viewModel(factory = viewModelFactory {
                    initializer { RecipesViewModel(container.recipeRepository, container.inventoryRepository, createSavedStateHandle()) }
                })
                val state by vm.uiState.collectAsStateWithLifecycle()
                RecipesScreen(state, vm::change, vm::search, vm::pick) { nav.navigate("recipe/$it") }
            }
            composable("recipe/{recipeId}") {
                val vm: RecipeDetailViewModel = viewModel(factory = viewModelFactory {
                    initializer { RecipeDetailViewModel(container.recipeRepository, createSavedStateHandle()) }
                })
                val state by vm.uiState.collectAsStateWithLifecycle()
                RecipeDetailScreen(state, vm::load)
            }
            composable("impact") {
                val vm: ImpactViewModel = viewModel(factory = viewModelFactory {
                    initializer { ImpactViewModel(container.inventoryRepository) }
                })
                val state by vm.uiState.collectAsStateWithLifecycle()
                ImpactScreen(state, vm::retry)
            }
            composable("nearby") {
                val vm: NearbyViewModel = viewModel(factory = viewModelFactory {
                    initializer { NearbyViewModel(container.donationPointRepository, container.settingsRepository,
                        container.locationProvider) }
                })
                val state by vm.uiState.collectAsStateWithLifecycle()
                NearbyScreen(state, NearbyActions(
                    onAccept = vm::acceptLocation, onDecline = vm::declineLocation,
                    onPermissionResult = vm::permissionResult, onLocate = vm::locate,
                    onRadius = vm::setRadius, onKind = vm::toggleKind, onQuery = vm::search,
                    onRetry = vm::retry, onNoticeShown = vm::noticeShown))
            }
            composable("settings") {
                SettingsScreen(settings, AccountPanel(account.session.family.name, account.session.family.email,
                    account.profile.name, syncStatus.pending, accountVM::switchProfile, accountVM::signOut), SettingsActions(
                    onDark = settingsVM::dark, onSort = settingsVM::sort, onTip = settingsVM::tip,
                    onNotifications = settingsVM::notifications, onAlert48 = settingsVM::alert48,
                    onAlert24 = settingsVM::alert24, onTestAlert = settingsVM::testAlert,
                    onPermissionDenied = settingsVM::permissionDenied, onCheckService = settingsVM::checkService,
                    onCheckServer = settingsVM::checkServer, onLocationConsent = settingsVM::locationConsent,
                    onRestartOnboarding = settingsVM::restartOnboarding, onRetry = settingsVM::retry,
                    onMessageShown = settingsVM::messageShown))
            }
        }
    }
}

private fun NavHostController.goToTab(route: String) = navigate(route) {
    popUpTo(graph.startDestinationId) { saveState = true }
    launchSingleTop = true; restoreState = true
}
