package com.alphavpn.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent

/**
 * «Защита отключилась»: пользователь узнаёт об обрыве туннеля сразу, а не при следующем
 * открытии приложения. Уведомление снимается, как только соединение вернулось.
 */
object TunnelNotice {
    private const val CHANNEL_ID = "alphavpn_guard"
    private const val NOTIFICATION_ID = 4243

    fun show(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "AlphaVPN — защита", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Обрыв туннеля и восстановление соединения"
                }
            )
        }
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val content = PendingIntent.getActivity(
            context, NOTIFICATION_ID, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_alphavpn)
            .setContentTitle("Защита отключилась")
            .setContentText("Не удалось восстановить туннель. Откройте AlphaVPN и подключитесь снова.")
            .setAutoCancel(true)
            .setContentIntent(content)
            .build()
        try {
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS запрещено — уведомление просто не показывается.
        }
    }

    fun clear(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        manager.cancel(NOTIFICATION_ID)
    }
}
