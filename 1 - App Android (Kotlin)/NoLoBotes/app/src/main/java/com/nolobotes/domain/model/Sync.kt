package com.nolobotes.domain.model

/**
 * Dónde está cada alimento o retiro respecto al servidor (RF-24). LOCAL: solo en el teléfono (falta POST).
 * PENDIENTE: el servidor lo tiene, pero cambió en el teléfono (falta PUT). SINCRONIZADO: igual en ambos.
 */
enum class SyncState { LOCAL, PENDIENTE, SINCRONIZADO }

/** Por qué no se completó una llamada al servidor. Los escenarios de error que pide la tarea del curso. */
enum class SyncProblemKind { SIN_INTERNET, SIN_SERVIDOR, TIEMPO_AGOTADO, RECHAZADO, ERROR_SERVIDOR, INESPERADO }
data class SyncProblem(val kind: SyncProblemKind, val message: String, val httpCode: Int? = null) {
    /** Solo un rechazo (4xx) no se arregla reintentando; lo demás es de red o del servidor. */
    val retryable get() = kind != SyncProblemKind.RECHAZADO
    val offline get() = kind == SyncProblemKind.SIN_INTERNET || kind == SyncProblemKind.SIN_SERVIDOR
}

/** Qué pasó con un dato en una sincronización; [method] es el método HTTP que lo confirmó. */
enum class SyncAction(val method: String) {
    CREADO("POST"), ACTUALIZADO("PUT"), RECREADO("POST"), RETIRO("POST"), DESCARGADO("GET"),
    CAMBIADO_EN_SERVIDOR("GET"), RETIRO_DESCARGADO("GET")
}
data class SyncChange(val action: SyncAction, val name: String, val httpCode: Int)
data class SyncReport(val changes: List<SyncChange> = emptyList(), val problem: SyncProblem? = null, val at: Long)

/** Lo que la interfaz necesita saber de la sincronización, observable como StateFlow. */
data class SyncStatus(
    val syncing: Boolean = false, val online: Boolean = true,
    /** Alimentos y retiros guardados en el teléfono que el servidor todavía no confirmó. */
    val pending: Int = 0,
    /** Alimentos activos que el servidor ya confirmó. */
    val backedUp: Int = 0,
    val lastReport: SyncReport? = null
)

sealed interface DeleteResult {
    /** [httpCode] null: nunca llegó al servidor y solo se borró del teléfono. 404: el servidor ya no lo tenía. */
    data class Deleted(val name: String, val httpCode: Int?) : DeleteResult
    /** Regla de negocio: no se envía el DELETE (o el servidor respondió 409). */
    data class Blocked(val message: String) : DeleteResult
    data class Failed(val problem: SyncProblem) : DeleteResult
}

/** Pruebas del panel de Ajustes: cada una provoca una respuesta real del servidor. */
enum class ServerProbe(val label: String) {
    ESTADO("Probar conexión"), ID_INEXISTENTE("Id inexistente (404)"),
    DATOS_INVALIDOS("Datos inválidos (400)"), RESPUESTA_LENTA("Respuesta lenta (timeout)")
}

/** Mensaje para el usuario con lo que el servidor confirmó, con el método y el código HTTP reales. */
object SyncMessages {
    fun summary(report: SyncReport): String? {
        val changes = report.changes
        if (changes.isEmpty()) return null
        if (changes.size == 1) return single(changes.single())
        val actions = changes.map { it.action }.toSet()
        if (changes.map { it.name }.distinct().size == 1 && actions == setOf(SyncAction.ACTUALIZADO, SyncAction.RETIRO)) {
            return "El retiro de «${changes.first().name}» se registró en el servidor (" +
                changes.joinToString(" · ") { "${it.action.method} ${it.httpCode}" } + ")."
        }
        val parts = changes.groupBy { it.action }.toSortedMap().map { (action, list) ->
            "${list.size} ${label(action, list.size)} (${action.method} ${list.first().httpCode})"
        }
        return "Servidor: " + parts.joinToString(", ") + "."
    }

    private fun single(c: SyncChange) = when (c.action) {
        SyncAction.CREADO -> "«${c.name}» se respaldó en el servidor (POST ${c.httpCode})."
        SyncAction.ACTUALIZADO -> "«${c.name}» se actualizó en el servidor (PUT ${c.httpCode})."
        SyncAction.RECREADO -> "«${c.name}» no estaba en el servidor (404) y se volvió a subir (POST ${c.httpCode})."
        SyncAction.RETIRO -> "El retiro de «${c.name}» se registró en el servidor (POST ${c.httpCode})."
        SyncAction.DESCARGADO -> "«${c.name}» llegó desde el servidor (GET ${c.httpCode})."
        SyncAction.CAMBIADO_EN_SERVIDOR -> "«${c.name}» se actualizó con los datos del servidor (GET ${c.httpCode})."
        SyncAction.RETIRO_DESCARGADO -> "Un retiro de «${c.name}» llegó desde el servidor (GET ${c.httpCode})."
    }

    private fun label(action: SyncAction, n: Int): String {
        val one = n == 1
        return when (action) {
            SyncAction.CREADO -> if (one) "nuevo" else "nuevos"
            SyncAction.ACTUALIZADO -> if (one) "actualizado" else "actualizados"
            SyncAction.RECREADO -> if (one) "vuelto a subir tras un 404" else "vueltos a subir tras un 404"
            SyncAction.RETIRO -> if (one) "retiro" else "retiros"
            SyncAction.DESCARGADO -> if (one) "descargado" else "descargados"
            SyncAction.CAMBIADO_EN_SERVIDOR -> if (one) "cambiado en el servidor" else "cambiados en el servidor"
            SyncAction.RETIRO_DESCARGADO -> if (one) "retiro descargado" else "retiros descargados"
        }
    }
}
