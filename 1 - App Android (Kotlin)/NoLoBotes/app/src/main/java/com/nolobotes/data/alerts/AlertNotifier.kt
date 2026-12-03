package com.nolobotes.data.alerts

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.nolobotes.MainActivity
import com.nolobotes.R
import com.nolobotes.domain.model.AlertDigest
import com.nolobotes.domain.model.AlertMessage

/** Canal y notificación de vencimientos. No decide qué avisar: eso es ExpirationAlertPolicy. */
object AlertNotifier {
    const val CHANNEL_ID = "vencimientos"
    private const val NOTIFICATION_ID = 1201

    fun createChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(CHANNEL_ID, "Alimentos por vencer", NotificationManager.IMPORTANCE_DEFAULT)
            .apply { description = "Aviso diario de alimentos que vencen en las próximas 48 horas." }
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    fun canNotify(context: Context): Boolean =
        (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context,
            Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) &&
            NotificationManagerCompat.from(context).areNotificationsEnabled()

    /** Devuelve false si el sistema no permite notificar (permiso denegado o canal desactivado). */
    fun show(context: Context, digest: AlertDigest, manual: Boolean): Boolean {
        if (!canNotify(context)) return false
        val (title, lines) = AlertMessage.build(digest, manual) ?: return true
        val open = PendingIntent.getActivity(context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(title)
            .setContentText(lines.first())
            .setStyle(NotificationCompat.BigTextStyle().bigText(lines.joinToString("\n")))
            .setContentIntent(open).setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT).build()
        try { NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notification) }
        catch (_: SecurityException) { return false }
        return true
    }
}
