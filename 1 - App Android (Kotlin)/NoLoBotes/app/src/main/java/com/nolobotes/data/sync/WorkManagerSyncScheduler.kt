package com.nolobotes.data.sync

import android.content.Context
import androidx.work.*
import com.nolobotes.domain.repository.SyncScheduler
import java.util.concurrent.TimeUnit

/** Un único reintento programado, que solo corre con red y espera 30 s, 60 s, 120 s… entre intentos. */
class WorkManagerSyncScheduler(context: Context) : SyncScheduler {
    private val work = WorkManager.getInstance(context.applicationContext)

    override fun scheduleRetry() {
        val request = OneTimeWorkRequestBuilder<SyncWorker>()
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInitialDelay(15, TimeUnit.SECONDS)
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
            .build()
        // KEEP: si ya hay un reintento esperando, no se agrega otro.
        work.enqueueUniqueWork(NAME, ExistingWorkPolicy.KEEP, request)
    }

    private companion object { const val NAME = "sincronizar_inventario" }
}
