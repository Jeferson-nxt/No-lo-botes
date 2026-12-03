package com.nolobotes.data.alerts

import android.content.Context
import androidx.work.*
import com.nolobotes.domain.repository.AlertScheduler
import java.time.Duration
import java.time.LocalDateTime
import java.time.LocalTime
import java.util.concurrent.TimeUnit

/** Un único trabajo periódico (≈ 9:00 cada día). WorkManager lo conserva tras reiniciar el teléfono. */
class WorkManagerAlertScheduler(context: Context) : AlertScheduler {
    private val work = WorkManager.getInstance(context.applicationContext)

    override fun enableDaily() {
        val request = PeriodicWorkRequestBuilder<ExpirationAlertWorker>(1, TimeUnit.DAYS)
            .setInitialDelay(untilNextNine().toMinutes(), TimeUnit.MINUTES)
            .build()
        // KEEP: abrir la app cada día no reinicia el reloj del aviso.
        work.enqueueUniquePeriodicWork(DAILY, ExistingPeriodicWorkPolicy.KEEP, request)
    }
    override fun disable() { work.cancelUniqueWork(DAILY) }
    override fun runNow() {
        work.enqueueUniqueWork(NOW, ExistingWorkPolicy.REPLACE, OneTimeWorkRequestBuilder<ExpirationAlertWorker>()
            .setInputData(workDataOf(ExpirationAlertWorker.KEY_MANUAL to true)).build())
    }
    private fun untilNextNine(): Duration {
        val now = LocalDateTime.now()
        var next = now.with(LocalTime.of(9, 0))
        if (!next.isAfter(now)) next = next.plusDays(1)
        return Duration.between(now, next)
    }
    private companion object {
        const val DAILY = "aviso_vencimientos_diario"
        const val NOW = "aviso_vencimientos_prueba"
    }
}
