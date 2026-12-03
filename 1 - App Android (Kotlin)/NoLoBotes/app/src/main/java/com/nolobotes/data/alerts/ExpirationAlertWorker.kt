package com.nolobotes.data.alerts

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.nolobotes.NoLoBotesApplication
import com.nolobotes.domain.model.ExpirationAlertPolicy
import kotlinx.coroutines.flow.first
import java.time.LocalDate

/** Revisa el inventario en Room una vez al día y avisa según las preferencias de DataStore. */
class ExpirationAlertWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val manual = inputData.getBoolean(KEY_MANUAL, false)
        val container = (applicationContext as NoLoBotesApplication).container
        return try {
            val settings = container.settingsRepository.settings.first()
            if (!settings.notificationsEnabled && !manual) return Result.success()
            val foods = container.inventoryRepository.observeFoods().first()
            val digest = ExpirationAlertPolicy.digest(foods, LocalDate.now(), settings)
            AlertNotifier.show(applicationContext, digest, manual)
            Result.success()
        } catch (_: Exception) {
            Result.retry()
        }
    }
    companion object { const val KEY_MANUAL = "manual" }
}
