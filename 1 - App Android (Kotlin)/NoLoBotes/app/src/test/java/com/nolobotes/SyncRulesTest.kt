package com.nolobotes

import com.nolobotes.domain.model.*
import com.nolobotes.viewmodel.ServerUiState
import org.junit.Assert.*
import org.junit.Test

/** Reglas puras de la sincronización: estados de la tarjeta del servidor y mensajes con el código HTTP real. */
class SyncRulesTest {
    private val ok = SyncReport(at = 1)

    @Test fun serverCardShowsTheStatesOfTheTask() {
        assertEquals(ServerUiState.Unknown, ServerUiState.from(SyncStatus(), 0))
        assertEquals(ServerUiState.Syncing(2), ServerUiState.from(SyncStatus(syncing = true, pending = 2), 3))
        assertEquals(ServerUiState.Synced(4, 0, 1), ServerUiState.from(SyncStatus(backedUp = 4, lastReport = ok), 4))
        assertEquals(ServerUiState.Empty, ServerUiState.from(SyncStatus(lastReport = ok), 0))
        val down = SyncReport(problem = SyncProblem(SyncProblemKind.SIN_SERVIDOR, "No se pudo conectar."), at = 2)
        assertEquals(ServerUiState.Offline("No se pudo conectar.", 1), ServerUiState.from(SyncStatus(pending = 1, lastReport = down), 1))
        assertTrue("Sin red manda aunque la última vez saliera bien",
            ServerUiState.from(SyncStatus(online = false, lastReport = ok), 1) is ServerUiState.Offline)
        val failed = SyncReport(problem = SyncProblem(SyncProblemKind.ERROR_SERVIDOR, "Error interno del servidor (500).", 500), at = 3)
        assertEquals(ServerUiState.Error("Error interno del servidor (500).", 0), ServerUiState.from(SyncStatus(lastReport = failed), 2))
    }
    @Test fun messagesSayWhatTheServerConfirmed() {
        fun summary(vararg changes: SyncChange) = SyncMessages.summary(SyncReport(changes.toList(), at = 0))
        assertNull(summary())
        assertEquals("«Leche» se respaldó en el servidor (POST 201).", summary(SyncChange(SyncAction.CREADO, "Leche", 201)))
        assertEquals("«Pan» no estaba en el servidor (404) y se volvió a subir (POST 201).",
            summary(SyncChange(SyncAction.RECREADO, "Pan", 201)))
        assertEquals("El retiro de «Leche» se registró en el servidor (PUT 200 · POST 201).",
            summary(SyncChange(SyncAction.ACTUALIZADO, "Leche", 200), SyncChange(SyncAction.RETIRO, "Leche", 201)))
        assertEquals("Servidor: 2 nuevos (POST 201), 3 descargados (GET 200).", summary(
            SyncChange(SyncAction.DESCARGADO, "Arroz", 200), SyncChange(SyncAction.CREADO, "Leche", 201),
            SyncChange(SyncAction.DESCARGADO, "Tomate", 200), SyncChange(SyncAction.CREADO, "Pan", 201),
            SyncChange(SyncAction.DESCARGADO, "Yogur", 200)))
    }
    @Test fun onlyRejectionsAreNotRetried() {
        assertFalse(SyncProblem(SyncProblemKind.RECHAZADO, "Datos inválidos (400).", 400).retryable)
        assertTrue(SyncProblem(SyncProblemKind.TIEMPO_AGOTADO, "Tardó demasiado.").retryable)
        assertTrue(SyncProblem(SyncProblemKind.ERROR_SERVIDOR, "Error (503).", 503).retryable)
        assertTrue(SyncProblem(SyncProblemKind.SIN_SERVIDOR, "Sin servidor.").offline)
    }
}
