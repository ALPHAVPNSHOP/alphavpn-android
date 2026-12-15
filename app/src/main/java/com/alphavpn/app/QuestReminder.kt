package com.alphavpn.app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.util.Calendar

/**
 * Daily "collect the bonus" reminder.
 *
 * The alarm is rescheduled after every fire and on boot, because reboot clears pending alarms. The
 * notification is skipped when the app was already opened today, so the reminder never nags an active user.
 */
object QuestReminder {
    private const val CHANNEL_ID = "alphavpn_bonus"
    private const val NOTIFICATION_ID = 4242
    private const val REQUEST_CODE = 4242
    private const val HOUR = 12

    private fun today(): String {
        val now = Calendar.getInstance()
        return "%04d-%02d-%02d".format(now.get(Calendar.YEAR), now.get(Calendar.MONTH) + 1, now.get(Calendar.DAY_OF_MONTH))
    }

    fun schedule(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pending = pendingIntent(context)
        manager.cancel(pending)
        manager.setInexactRepeating(AlarmManager.RTC_WAKEUP, nextTriggerMillis(), AlarmManager.INTERVAL_DAY, pending)
    }

    fun markOpenedToday(context: Context) {
        context.getSharedPreferences("alphavpn", Context.MODE_PRIVATE).edit()
            .putString("bonus_seen_day", today()).apply()
    }

    private fun openedToday(context: Context): Boolean =
        context.getSharedPreferences("alphavpn", Context.MODE_PRIVATE).getString("bonus_seen_day", "") == today()

    private fun nextTriggerMillis(): Long {
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, HOUR)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_MONTH, 1)
        }
        return next.timeInMillis
    }

    private fun pendingIntent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context, REQUEST_CODE, Intent(context, QuestReminderReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    internal fun show(context: Context) {
        if (openedToday(context)) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "AlphaVPN — бонусы", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "Напоминание забрать ежедневный бонус"
                }
            )
        }
        val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val content = PendingIntent.getActivity(
            context, NOTIFICATION_ID, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_alphavpn)
            .setContentTitle("Бонус ждёт")
            .setContentText("Загляните в «Квесты» и заберите бесплатные часы")
            .setAutoCancel(true)
            .setContentIntent(content)
            .build()
        try {
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS was denied: the reminder is simply not shown.
        }
    }
}

class QuestReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        QuestReminder.show(context)
        QuestReminder.schedule(context)
    }
}
