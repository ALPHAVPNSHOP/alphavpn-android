package com.alphavpn.app

import android.app.PendingIntent
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** Quick Settings tile: connect or drop the tunnel without opening the app. */
class VpnTileService : TileService() {
    override fun onStartListening() = refreshTile()

    override fun onClick() {
        val toggle = { toggleTunnel() }
        if (isLocked) unlockAndRun(toggle) else toggle()
    }

    private fun toggleTunnel() {
        if (AlphaVpnService.running || AlphaVpnService.starting) {
            startService(Intent(this, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP).putExtra(AlphaVpnService.EXTRA_SOURCE, "шторка"))
            refreshTile()
            return
        }
        val config = NativeApi.lastConfig(this)
        // Without a saved config or with a revoked VPN consent the user has to pick a location.
        if (config == null || VpnService.prepare(this) != null) {
            openApp()
            return
        }
        startService(
            Intent(this, AlphaVpnService::class.java)
                .setAction(AlphaVpnService.ACTION_START)
                .putExtra(AlphaVpnService.EXTRA_CONFIG, config)
        )
        refreshTile()
    }

    private fun refreshTile() {
        val tile = qsTile ?: return
        tile.state = when {
            AlphaVpnService.starting -> Tile.STATE_ACTIVE
            AlphaVpnService.running -> Tile.STATE_ACTIVE
            else -> Tile.STATE_INACTIVE
        }
        tile.subtitle = when {
            AlphaVpnService.starting -> "Подключение"
            AlphaVpnService.running -> "Включён"
            else -> "Выключен"
        }
        tile.updateTile()
    }

    private fun openApp() {
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}
