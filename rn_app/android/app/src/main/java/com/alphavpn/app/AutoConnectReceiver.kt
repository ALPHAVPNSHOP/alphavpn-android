package com.alphavpn.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService

/** Restores the tunnel after a reboot or an app update when the user opted in. */
class AutoConnectReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> Unit
            else -> return
        }
        if (!NativeApi.autoConnectEnabled(context)) return
        val config = NativeApi.lastConfig(context)
        if (config == null) {
            AppEventLog.record(context, "АВТО", "Автоподключение пропущено: нет сохранённой конфигурации")
            return
        }
        // The VPN consent survives reboots; if it was revoked Android needs an interactive prompt.
        if (VpnService.prepare(context) != null) {
            AppEventLog.record(context, "АВТО", "Автоподключение пропущено: разрешение VPN отозвано")
            return
        }
        try {
            context.startService(
                Intent(context, AlphaVpnService::class.java)
                    .setAction(AlphaVpnService.ACTION_START)
                    .putExtra(AlphaVpnService.EXTRA_CONFIG, config)
            )
            AppEventLog.record(context, "АВТО", "Автоподключение после перезагрузки")
        } catch (e: Exception) {
            AppEventLog.record(context, "АВТО", "Автоподключение не удалось: ${e.javaClass.simpleName}")
        }
    }
}
