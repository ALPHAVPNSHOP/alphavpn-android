package com.alphavpn.app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Server-driven messages without Firebase: the app polls the backend queue and shows a local
 * notification for each message it has not seen yet, then reports the delivery back.
 *
 * The queue lives in push_messages and is filled from the admin panel, so an operator can reach
 * trial users or paying customers without publishing a new build.
 */
object PushClient {
    private const val CHANNEL_ID = "alphavpn_messages"
    private const val NOTIFICATION_BASE = 5200

    data class Message(val id: Int, val title: String, val body: String)

    /** Returns how many notifications were shown. Network errors bubble up to the worker. */
    fun sync(context: Context): Int {
        val token = context.getSharedPreferences("alphavpn", Context.MODE_PRIVATE).getString("token", null)
        val headers = NativeApi.apiHeaders(context)
        val messages = Api.pushPending(token, headers)
        if (messages.isEmpty()) return 0
        ensureChannel(context)
        val delivered = mutableListOf<Int>()
        for (message in messages) {
            if (show(context, message)) delivered += message.id
        }
        if (delivered.isNotEmpty()) Api.pushSeen(token, headers, delivered)
        return delivered.size
    }

    @Suppress("DEPRECATION")
    private fun builder(context: Context): android.app.Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(context, CHANNEL_ID)
        } else {
            android.app.Notification.Builder(context)
        }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "AlphaVPN — сообщения", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Новости и предложения от AlphaVPN"
            }
        )
    }

    private fun show(context: Context, message: Message): Boolean {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return false
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val content = PendingIntent.getActivity(
            context, message.id, open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val built = builder(context)
            .setSmallIcon(R.drawable.ic_stat_alphavpn)
            .setContentTitle(message.title)
            .setContentText(message.body)
            .setStyle(android.app.Notification.BigTextStyle().bigText(message.body))
            .setAutoCancel(true)
            .setContentIntent(content)
            .build()
        return try {
            manager.notify(NOTIFICATION_BASE + message.id, built)
            true
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS was denied: nothing to show, but the message stays unseen on the server.
            false
        }
    }
}
