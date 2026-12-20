package com.alphavpn.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.widget.RemoteViews

/** Home-screen widget: connection state and a one-tap toggle. */
class VpnWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(context, manager, it) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_TOGGLE -> toggle(context)
            ACTION_REFRESH -> refresh(context)
        }
    }

    private fun toggle(context: Context) {
        if (AlphaVpnService.running || AlphaVpnService.starting) {
            context.startService(Intent(context, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP).putExtra(AlphaVpnService.EXTRA_SOURCE, "виджет"))
            refresh(context)
            return
        }
        val config = NativeApi.lastConfig(context)
        // Without a saved config or with a revoked VPN consent the app has to open.
        if (config == null || VpnService.prepare(context) != null) {
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                context.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            return
        }
        context.startService(
            Intent(context, AlphaVpnService::class.java)
                .setAction(AlphaVpnService.ACTION_START)
                .putExtra(AlphaVpnService.EXTRA_CONFIG, config)
        )
        refresh(context)
    }

    companion object {
        private const val ACTION_TOGGLE = "com.alphavpn.app.WIDGET_TOGGLE"
        private const val ACTION_REFRESH = "com.alphavpn.app.WIDGET_REFRESH"

        /** Repaint every widget after the tunnel state changed. */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, VpnWidget::class.java))
                .forEach { render(context, manager, it) }
        }

        private fun render(context: Context, manager: AppWidgetManager, widgetId: Int) {
            val views = RemoteViews(context.packageName, R.layout.widget_vpn)
            val active = AlphaVpnService.running || AlphaVpnService.starting
            views.setTextViewText(
                R.id.widget_state,
                when {
                    AlphaVpnService.starting -> "Подключение…"
                    AlphaVpnService.running -> "VPN включён"
                    else -> "VPN выключен"
                }
            )
            views.setTextViewText(R.id.widget_toggle, if (active) "Отключить" else "Подключить")
            val intent = Intent(context, VpnWidget::class.java).setAction(ACTION_TOGGLE)
            val pending = PendingIntent.getBroadcast(
                context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_toggle, pending)
            manager.updateAppWidget(widgetId, views)
        }
    }
}
