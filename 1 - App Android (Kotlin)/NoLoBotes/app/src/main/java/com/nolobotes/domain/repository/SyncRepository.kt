package com.nolobotes.domain.repository

import com.nolobotes.domain.model.*
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow

/**
 * Respaldo del inventario en el servidor NoLoBotes (RF-24). El teléfono guarda primero en Room, así que la app
 * sigue funcionando sin conexión; este contrato sube los cambios (POST, PUT), lee el servidor (GET) y elimina (DELETE).
 */
interface SyncRepository {
    val status: StateFlow<SyncStatus>
    /** Pide sincronizar sin esperar: al abrir el inventario, después de guardar o retirar, al tocar Sincronizar. */
    fun requestSync()
    /** Sincroniza y devuelve lo que confirmó el servidor o el problema que lo impidió. */
    suspend fun syncNow(): SyncReport
    /** DELETE en el servidor y después en el teléfono. Solo para alimentos registrados por error, sin retiros. */
    suspend fun deleteFood(id: String): DeleteResult
    /** Borra del teléfono alimentos y retiros, sin chocar con una sincronización en curso. Para cerrar sesión o cambiar de familia. */
    suspend fun clearLocalData()
    /** Una solicitud real para el panel de Ajustes: método, endpoint, código HTTP y milisegundos. */
    suspend fun checkServer(probe: ServerProbe): ServiceCheck
}

/** ¿El teléfono tiene red? La implementación usa ConnectivityManager; las pruebas, un flujo fijo. */
interface ConnectivityObserver {
    val isOnline: Flow<Boolean>
}

/** Reintento en segundo plano cuando quedan cambios sin subir. La implementación usa WorkManager. */
interface SyncScheduler {
    fun scheduleRetry()
}
