package com.alphavpn.app

import hev.htproxy.TProxyService

import android.content.Intent
import android.net.VpnService
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import java.io.File

class AlphaVpnService : VpnService() {

    private var tun: ParcelFileDescriptor? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> stopVpn(null)
            ACTION_START -> intent.getStringExtra(EXTRA_CONFIG)?.let { startVpn(it) }
        }
        return START_NOT_STICKY
    }

    private fun startVpn(config: String) {
        if (running) return
        AppEventLog.record(this, "VPN", "Начато подключение")
        try {
            CrashLog.step("xray-start")
            XrayCore.start(this, config)

            val builder = Builder()
                .setSession("ALPHAVPN")
                .setMtu(8500)
                .addAddress("198.18.0.1", 30)
                .addRoute("0.0.0.0", 0)
                .addDnsServer("1.1.1.1")
                .addDnsServer("8.8.8.8")
            // Kill Switch: блокировать весь трафик при обрыве туннеля
            .setBlocking(true)
            // РўСЂР°С„РёРє СЃР°РјРѕРіРѕ РїСЂРёР»РѕР¶РµРЅРёСЏ (РІ С‚.С‡. СЃРѕРєРµС‚С‹ Xray Рє СЃРµСЂРІРµСЂСѓ) РёРґС‘С‚ РјРёРјРѕ С‚СѓРЅРЅРµР»СЏ
            builder.addDisallowedApplication(packageName)

            CrashLog.step("establish")
            val pfd = builder.establish() ?: throw IllegalStateException("VPN РЅРµ СЂР°Р·СЂРµС€С‘РЅ СЃРёСЃС‚РµРјРѕР№")
            tun = pfd

            val yml = File(filesDir, "hev.yml")
            yml.writeText(
                "tunnel:\n  mtu: 8500\n  ipv4: 198.18.0.1\n" +
                "socks5:\n  port: ${XrayConfig.SOCKS_PORT}\n  address: 127.0.0.1\n  udp: 'udp'\n" +
                "misc:\n  log-level: warn\n"
            )
            CrashLog.step("hev-start")
            TProxyService.TProxyStartService(yml.absolutePath, pfd.fd)
            publish(true, null)
            AppEventLog.record(this, "VPN", "Туннель успешно подключён")
            CrashLog.step("ok")
        } catch (e: Throwable) {
            val safeError = e.message?.take(180) ?: e.javaClass.simpleName
            AppEventLog.record(this, "ОШИБКА", "Ошибка запуска VPN: $safeError")
            CrashLog.step("err:" + e.javaClass.simpleName)
            stopVpn(e.javaClass.simpleName)
        }
    }

    private fun stopVpn(error: String?) {
        if (running) AppEventLog.record(this, "VPN", if (error == null) "VPN отключён" else "VPN остановлен с ошибкой: $error")
        try { TProxyService.TProxyStopService() } catch (_: Throwable) { }
        XrayCore.stop()
        try { tun?.close() } catch (_: Exception) { }
        tun = null
        publish(false, error)
        stopSelf()
    }

    override fun onRevoke() { stopVpn(null) }
    override fun onDestroy() { if (running) stopVpn(null); super.onDestroy() }

    private fun publish(state: Boolean, error: String?) {
        running = state
        Handler(Looper.getMainLooper()).post { listener?.invoke(state, error) }
    }

    companion object {
        const val ACTION_START = "com.alphavpn.app.START"
        const val ACTION_STOP = "com.alphavpn.app.STOP"
        const val EXTRA_CONFIG = "config"
        @Volatile var running = false
        var listener: ((Boolean, String?) -> Unit)? = null
    }
}