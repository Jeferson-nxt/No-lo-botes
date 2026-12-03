package com.nolobotes.data.sync

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.nolobotes.NoLoBotesApplication

/** Sube los cambios pendientes cuando hay red, aunque la app esté cerrada. Lo programa WorkManagerSyncScheduler. */
class SyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val container = (applicationContext as NoLoBotesApplication).container
        val report = container.syncRepository.syncNow()
        // Servidor apagado, tiempo agotado o error 5xx: WorkManager lo vuelve a intentar con espera creciente.
        return if (report.problem?.retryable == true) Result.retry() else Result.success()
    }
}
