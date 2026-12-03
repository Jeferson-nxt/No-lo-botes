package com.nolobotes.data.repository

import androidx.room.withTransaction
import com.nolobotes.data.local.NoLoBotesDatabase
import com.nolobotes.data.local.entity.*
import com.nolobotes.data.remote.server.*
import com.nolobotes.domain.model.*
import com.nolobotes.domain.repository.*
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.math.abs

/**
 * Respaldo del inventario en el servidor NoLoBotes (RF-24). El teléfono es la fuente de verdad: guarda primero en
 * Room (la app funciona sin conexión) y después sube los cambios. Cada sincronización hace, en orden:
 *  1. GET alimentos: baja lo que solo tiene el servidor y marca para subir lo que el servidor perdió.
 *  2. POST de los alimentos nuevos y PUT de los cambiados. POST 409 → PUT (ya estaba); PUT 404 → POST (se perdió).
 *  3. GET movimientos y POST de los retiros pendientes. POST 409 = ya estaba.
 * Un Mutex evita dos sincronizaciones a la vez. Si falla la red o el servidor, WorkManager reintenta después.
 */
class ServerSyncRepository(
    private val database: NoLoBotesDatabase,
    private val api: NoLoBotesApiService,
    connectivity: ConnectivityObserver,
    private val scheduler: SyncScheduler,
    private val scope: CoroutineScope,
    private val clock: () -> Long = System::currentTimeMillis,
    private val hasSession: suspend () -> Boolean = { true }
) : SyncRepository {
    private val foods = database.alimentoDao()
    private val dao = database.syncDao()
    private val mutex = Mutex()
    private val syncing = MutableStateFlow(false)
    private val lastReport = MutableStateFlow<SyncReport?>(null)
    private val online = connectivity.isOnline.stateIn(scope, SharingStarted.Eagerly, true)

    override val status: StateFlow<SyncStatus> =
        combine(syncing, online, dao.observePending(), dao.observeBackedUp(), lastReport) { running, net, pending, backedUp, report ->
            SyncStatus(running, net, pending, backedUp, report)
        }.stateIn(scope, SharingStarted.Eagerly, SyncStatus())

    init {
        // Al volver la conexión se sube solo lo que se guardó sin red.
        scope.launch { online.drop(1).filter { it }.collect { syncNow() } }
    }

    override fun requestSync() {
        scope.launch { syncNow() }
    }

    override suspend fun syncNow(): SyncReport = mutex.withLock {
        // Sin sesión no hay a qué familia subir: los cambios esperan hasta el próximo ingreso.
        if (!hasSession()) return@withLock SyncReport(at = clock())
        syncing.value = true
        try {
            val tally = Tally()
            val stopped = try {
                sync(tally)
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                SyncProblem(SyncProblemKind.INESPERADO, "No se pudo completar la sincronización.")
            }
            SyncReport(tally.changes.toList(), stopped ?: tally.rejected, clock()).also { report ->
                lastReport.value = report
                if (report.problem?.retryable == true) scheduler.scheduleRetry()
            }
        } finally {
            syncing.value = false
        }
    }

    /** Lo que confirmó el servidor en esta sincronización y el primer rechazo (4xx), si lo hubo. */
    private class Tally {
        val changes = mutableListOf<SyncChange>()
        var rejected: SyncProblem? = null
        fun reject(problem: SyncProblem) { if (rejected == null) rejected = problem }
    }

    /** Devuelve el problema que detuvo la sincronización, o null si llegó al final. */
    private suspend fun sync(tally: Tally): SyncProblem? {
        val remoteFoods = when (val r = apiCall { api.listarAlimentos(ALL, null) }) {
            is ApiResult.Success -> r
            is ApiResult.HttpError -> return problem(r)
            is ApiResult.Failure -> return problem(r)
        }
        mergeFoods(remoteFoods.data, remoteFoods.code, tally)
        for (food in dao.pendingFoods()) pushFood(food, tally)?.let { return it }

        val remoteMovements = when (val r = apiCall { api.listarMovimientos() }) {
            is ApiResult.Success -> r
            is ApiResult.HttpError -> return problem(r)
            is ApiResult.Failure -> return problem(r)
        }
        mergeMovements(remoteMovements.data, remoteMovements.code, tally)
        for (movement in dao.pendingMovements()) pushMovement(movement, tally)?.let { return it }
        return null
    }

    private suspend fun mergeFoods(remote: List<AlimentoDto>, code: Int, tally: Tally) {
        val seen = HashSet<String>()
        database.withTransaction {
            for (dto in remote) {
                val server = dto.toEntityOrNull() ?: continue   // no cumple las reglas de la app: se ignora
                seen += server.idAlimento
                val local = foods.getById(server.idAlimento)
                if (local == null) {
                    foods.insert(server)
                    if (server.activo) tally.changes += SyncChange(SyncAction.DESCARGADO, server.nombre, code)
                } else if (local.syncState == SyncState.SINCRONIZADO.name && !local.sameDataAs(server)) {
                    foods.update(server)
                    tally.changes += SyncChange(SyncAction.CAMBIADO_EN_SERVIDOR, server.nombre, code)
                }
                // LOCAL o PENDIENTE: gana el cambio hecho en el teléfono, que se sube a continuación.
            }
        }
        // Lo que el servidor ya no tiene (por ejemplo, tras reiniciar su base) se vuelve a subir.
        dao.syncedFoodIds().filterNot { it in seen }.chunked(500).forEach { dao.markFoodsForUpload(it) }
    }

    private suspend fun pushFood(food: AlimentoEntity, tally: Tally): SyncProblem? {
        val request = food.toRequest()
        val isNew = food.syncState == SyncState.LOCAL.name
        var action = if (isNew) SyncAction.CREADO else SyncAction.ACTUALIZADO
        var result = if (isNew) apiCall { api.crearAlimento(request) }
            else apiCall { api.actualizarAlimento(food.idAlimento, request.copy(id = null)) }
        if (isNew && result is ApiResult.HttpError && result.code == 409) {
            // Ya estaba: un POST anterior llegó, pero su respuesta se perdió. Se actualiza.
            action = SyncAction.ACTUALIZADO
            result = apiCall { api.actualizarAlimento(food.idAlimento, request.copy(id = null)) }
        } else if (!isNew && result is ApiResult.HttpError && result.code == 404) {
            // El servidor lo perdió: se vuelve a crear con el mismo id.
            action = SyncAction.RECREADO
            result = apiCall { api.crearAlimento(request) }
        }
        return when (result) {
            is ApiResult.Success -> {
                dao.markFoodSynced(food.idAlimento, food.updatedAt)
                tally.changes += SyncChange(action, food.nombre, result.code)
                null
            }
            is ApiResult.HttpError -> {
                val problem = problem(result)
                if (problem.retryable) problem else { tally.reject(problem); null }
            }
            is ApiResult.Failure -> problem(result)
        }
    }

    private suspend fun mergeMovements(remote: List<MovimientoDto>, code: Int, tally: Tally) {
        val local = dao.movementIds().toHashSet()
        val seen = HashSet<String>()
        database.withTransaction {
            for (dto in remote) {
                val movement = dto.toEntityOrNull() ?: continue
                seen += movement.idMovimiento
                if (movement.idMovimiento in local || foods.getById(movement.idAlimento) == null) continue
                dao.insertMovementIfAbsent(movement)
                tally.changes += SyncChange(SyncAction.RETIRO_DESCARGADO, movement.nombreAlimento, code)
            }
        }
        dao.syncedMovementIds().filterNot { it in seen }.chunked(500).forEach { dao.markMovementsForUpload(it) }
    }

    private suspend fun pushMovement(movement: MovimientoAlimentoEntity, tally: Tally): SyncProblem? =
        when (val r = apiCall { api.registrarMovimiento(movement.toRequest()) }) {
            is ApiResult.Success -> {
                dao.markMovementSynced(movement.idMovimiento)
                tally.changes += SyncChange(SyncAction.RETIRO, movement.nombreAlimento, r.code)
                null
            }
            is ApiResult.HttpError -> when {
                r.code == 409 -> { dao.markMovementSynced(movement.idMovimiento); null }   // ya estaba en el servidor
                r.code >= 500 -> problem(r)
                else -> { tally.reject(problem(r)); null }
            }
            is ApiResult.Failure -> problem(r)
        }

    override suspend fun clearLocalData() = mutex.withLock {
        database.withTransaction { dao.deleteAllMovements(); dao.deleteAllFoods() }
        lastReport.value = null
    }

    override suspend fun deleteFood(id: String): DeleteResult = mutex.withLock {
        val food = foods.getById(id) ?: return@withLock DeleteResult.Blocked("Este alimento ya no está en el inventario.")
        // Regla de negocio (RN-20): con retiros no se borra, para no perder la trazabilidad (RN-07). No se envía el DELETE.
        if (dao.movementCount(id) > 0) return@withLock DeleteResult.Blocked(
            "«${food.nombre}» tiene retiros registrados. Usa «Usar / retirar» para sacarlo: así su historial sigue contando en tu impacto.")
        if (food.syncState == SyncState.LOCAL.name) {
            dao.deleteFood(id)
            return@withLock DeleteResult.Deleted(food.nombre, null)
        }
        // Solo se borra del teléfono cuando el servidor lo confirma: sin conexión no se simula el éxito.
        when (val r = apiCall { api.eliminarAlimento(id) }) {
            is ApiResult.Success -> { dao.deleteFood(id); DeleteResult.Deleted(food.nombre, r.code) }
            is ApiResult.HttpError -> when (r.code) {
                404 -> { dao.deleteFood(id); DeleteResult.Deleted(food.nombre, 404) }   // ya no estaba en el servidor
                409 -> DeleteResult.Blocked(r.message)
                else -> DeleteResult.Failed(problem(r))
            }
            is ApiResult.Failure -> DeleteResult.Failed(problem(r))
        }
    }

    override suspend fun checkServer(probe: ServerProbe): ServiceCheck {
        val (method, endpoint) = when (probe) {
            ServerProbe.ESTADO -> "GET" to "estado"
            ServerProbe.ID_INEXISTENTE -> "GET" to "alimentos/$MISSING_ID"
            ServerProbe.DATOS_INVALIDOS -> "POST" to "alimentos"
            ServerProbe.RESPUESTA_LENTA -> "GET" to "alimentos?demora=$SLOW_MS"
        }
        val start = System.nanoTime()
        val result: ApiResult<Any> = when (probe) {
            ServerProbe.ESTADO -> apiCall { api.estado() }
            ServerProbe.ID_INEXISTENTE -> apiCall { api.obtenerAlimento(MISSING_ID) }
            ServerProbe.DATOS_INVALIDOS -> apiCall { api.crearAlimento(INVALID) }
            ServerProbe.RESPUESTA_LENTA -> apiCall { api.listarAlimentos(ACTIVE, SLOW_MS) }
        }
        val millis = (System.nanoTime() - start) / 1_000_000
        return when (result) {
            is ApiResult.Success -> ServiceCheck(method, endpoint, result.code, millis, describe(result.data))
            is ApiResult.HttpError -> ServiceCheck(method, endpoint, result.code, millis, result.message)
            is ApiResult.Failure -> ServiceCheck(method, endpoint, null, millis, problem(result).message)
        }
    }

    private fun describe(data: Any) = when (data) {
        is EstadoDto -> "${data.estado ?: "OK"} · base de datos ${data.baseDeDatos ?: "?"} · ${data.alimentosActivos ?: 0} alimentos activos"
        is List<*> -> "OK · ${data.size} alimentos en JSON"
        else -> "OK"
    }

    private fun problem(r: ApiResult.HttpError) =
        SyncProblem(if (r.code >= 500) SyncProblemKind.ERROR_SERVIDOR else SyncProblemKind.RECHAZADO, r.message, r.code)

    private fun problem(r: ApiResult.Failure) =
        if (r.kind == SyncProblemKind.SIN_SERVIDOR && !online.value) SyncProblem(SyncProblemKind.SIN_INTERNET, "Sin conexión a Internet.")
        else SyncProblem(r.kind, r.message)

    private fun AlimentoEntity.sameDataAs(other: AlimentoEntity) = categoriaId == other.categoriaId &&
        nombre == other.nombre && abs(cantidad - other.cantidad) < 0.0005 && unidad == other.unidad &&
        ubicacion == other.ubicacion && fechaIngreso == other.fechaIngreso &&
        fechaVencimiento == other.fechaVencimiento && activo == other.activo &&
        registradoPorId == other.registradoPorId && registradoPor == other.registradoPor

    private companion object {
        const val ALL = "todos"
        const val ACTIVE = "activos"
        const val MISSING_ID = "00000000-0000-4000-8000-000000000000"
        const val SLOW_MS = 25_000L
        /** Viola tres reglas a propósito: nombre vacío, cantidad 0 y vencimiento anterior al ingreso. */
        val INVALID = AlimentoRequest(null, 1, "", 0.0, "unidad", "Despensa", "2026-10-18", "2026-10-01", true)
    }
}
