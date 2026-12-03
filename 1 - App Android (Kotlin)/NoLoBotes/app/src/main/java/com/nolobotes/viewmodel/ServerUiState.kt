package com.nolobotes.viewmodel

import com.nolobotes.domain.model.SyncStatus

/**
 * Estado de la conexión con el servidor para la tarjeta del inventario. Son los estados que pide la tarea del curso
 * (cargando, éxito, error, sin conexión y lista vacía), calculados a partir de [SyncStatus].
 */
sealed interface ServerUiState {
    /** Todavía no se consulta el servidor en esta sesión. */
    data object Unknown : ServerUiState
    data class Syncing(val pending: Int) : ServerUiState
    data class Synced(val backedUp: Int, val pending: Int, val at: Long) : ServerUiState
    /** Ni el servidor ni el teléfono tienen alimentos. */
    data object Empty : ServerUiState
    data class Offline(val message: String, val pending: Int) : ServerUiState
    data class Error(val message: String, val pending: Int) : ServerUiState

    companion object {
        fun from(status: SyncStatus, localFoods: Int): ServerUiState {
            val report = status.lastReport
            val problem = report?.problem
            return when {
                status.syncing -> Syncing(status.pending)
                !status.online -> Offline("Sin conexión a Internet.", status.pending)
                report == null -> Unknown
                problem != null && problem.offline -> Offline(problem.message, status.pending)
                problem != null -> Error(problem.message, status.pending)
                status.backedUp == 0 && localFoods == 0 -> Empty
                else -> Synced(status.backedUp, status.pending, report.at)
            }
        }
    }
}
