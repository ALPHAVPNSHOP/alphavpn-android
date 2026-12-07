package com.alphavpn.app

import hev.htproxy.TProxyService

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.net.TrafficStats
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import java.io.File
import java.net.InetAddress
import java.net.NetworkInterface
import java.util.Locale

class AlphaVpnService : VpnService() {

    private var tun: ParcelFileDescriptor? = null
    private var tunInterfaceName: String? = null
    private val trafficHandler = Handler(Looper.getMainLooper())
    private var trafficMonitoring = false
    private var foregroundStarted = false
    private var baselineRx = 0L
    private var baselineTx = 0L
    private var previousRx = 0L
    private var previousTx = 0L
    private var previousSampleAt = 0L
    private var currentRxRate = 0L
    private var currentTxRate = 0L
    private var sessionRx = 0L
    private var sessionTx = 0L

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> stopVpn(null)
            ACTION_START -> {
                try {
                    ensureNotificationChannel()
                    startForeground(NOTIFICATION_ID, buildNotification("Подключаемся…", "Запуск VPN-туннеля"))
                    foregroundStarted = true
                    intent.getStringExtra(EXTRA_CONFIG)?.let { startVpn(it) }
                        ?: stopVpn("Отсутствует конфигурация")
                } catch (e: Throwable) {
                    AppEventLog.record(this, "ОШИБКА", "Не удалось запустить уведомление VPN: ${e.javaClass.simpleName}")
                    stopVpn(e.javaClass.simpleName)
                }
            }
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
            // Трафик самого приложения (включая сокеты Xray к серверу) идёт мимо туннеля.
            builder.addDisallowedApplication(packageName)

            CrashLog.step("establish")
            val pfd = builder.establish() ?: throw IllegalStateException("VPN не разрешён системой")
            tun = pfd
            tunInterfaceName = findTunInterfaceName()

            val yml = File(filesDir, "hev.yml")
            yml.writeText(
                "tunnel:\n  mtu: 8500\n  ipv4: 198.18.0.1\n" +
                "socks5:\n  port: ${XrayConfig.SOCKS_PORT}\n  address: 127.0.0.1\n  udp: 'udp'\n" +
                "misc:\n  log-level: warn\n"
            )
            CrashLog.step("hev-start")
            TProxyService.TProxyStartService(yml.absolutePath, pfd.fd)
            running = true
            beginTrafficMonitoring()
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

    private fun beginTrafficMonitoring() {
        val initial = readTunCounters()
        if (initial == null) {
            AppEventLog.record(this, "ТРАФИК", "Не удалось определить счётчики TUN-интерфейса; проверяем повторно")
        }
        baselineRx = initial?.first ?: 0L
        baselineTx = initial?.second ?: 0L
        previousRx = baselineRx
        previousTx = baselineTx
        previousSampleAt = SystemClock.elapsedRealtime()
        currentRxRate = 0L
        currentTxRate = 0L
        sessionRx = 0L
        sessionTx = 0L
        trafficMonitoring = true
        trafficHandler.removeCallbacks(trafficTick)
        trafficHandler.post(trafficTick)
    }

    private val trafficTick = object : Runnable {
        override fun run() {
            if (!trafficMonitoring || !running) return
            val counters = readTunCounters()
            val now = SystemClock.elapsedRealtime()
            if (counters != null) {
                val rx = counters.first
                val tx = counters.second
                val elapsed = (now - previousSampleAt).coerceAtLeast(1L)
                currentRxRate = ((rx - previousRx).coerceAtLeast(0L) * 1000L) / elapsed
                currentTxRate = ((tx - previousTx).coerceAtLeast(0L) * 1000L) / elapsed
                sessionRx = (rx - baselineRx).coerceAtLeast(0L)
                sessionTx = (tx - baselineTx).coerceAtLeast(0L)
                previousRx = rx
                previousTx = tx
                previousSampleAt = now
            } else {
                currentRxRate = 0L
                currentTxRate = 0L
            }
            updateNotification()
            trafficHandler.postDelayed(this, 1000L)
        }
    }

    /**
     * Android's VPN TUN interface exposes kernel byte counters in /proc/net/dev.
     * RX is traffic delivered from the VPN userspace tunnel to device apps;
     * TX is traffic sent by device apps into the tunnel.
     */
    private fun findTunInterfaceName(): String? {
        return try {
            NetworkInterface.getByInetAddress(InetAddress.getByName("198.18.0.1"))?.name
        } catch (_: Exception) { null }
    }

    private fun readTunCounters(): Pair<Long, Long>? {
        return try {
            val interfaceName = tunInterfaceName ?: findTunInterfaceName()?.also { tunInterfaceName = it }

            // Prefer kernel counters from /proc/net/dev: some Android builds return
            // zero from TrafficStats for VPN interfaces even while packets flow.
            var rx = 0L
            var tx = 0L
            var found = false
            File("/proc/net/dev").forEachLine { line ->
                if (line.contains(":")) {
                    val name = line.substringBefore(":").trim()
                    val matchesTun = if (interfaceName != null) name == interfaceName
                        else name.matches(Regex("tun[0-9]+"))
                    if (matchesTun) {
                        val values = line.substringAfter(":").trim().split(Regex("\\s+"))
                        if (values.size >= 9) {
                            rx += values[0].toLongOrNull() ?: 0L
                            tx += values[8].toLongOrNull() ?: 0L
                            found = true
                        }
                    }
                }
            }
            if (found) return Pair(rx, tx)

            // Per-interface TrafficStats is a fallback when procfs is restricted.
            if (interfaceName != null) {
                val trafficRx = TrafficStats.getRxBytes(interfaceName)
                val trafficTx = TrafficStats.getTxBytes(interfaceName)
                if (trafficRx >= 0L && trafficTx >= 0L) return Pair(trafficRx, trafficTx)
            }
            null
        } catch (_: Exception) { null }
    }

    private fun updateNotification() {
        if (!foregroundStarted) return
        val title = "↓ ${formatRate(currentRxRate)}   ↑ ${formatRate(currentTxRate)}"
        val detail = "Получено: ${formatBytes(sessionRx)}  •  Отправлено: ${formatBytes(sessionTx)}\n" +
            "Всего за сессию: ${formatBytes(sessionRx + sessionTx)}"
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIFICATION_ID, buildNotification(title, detail))
    }

    private fun buildNotification(line: String, detail: String): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val contentPendingIntent = launchIntent?.let {
            PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val stopIntent = Intent(this, AlphaVpnService::class.java).setAction(ACTION_STOP)
        val stopPendingIntent = PendingIntent.getService(
            this, 1, stopIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return Notification.Builder(this, NOTIFICATION_CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_lock)
            .setContentTitle("AlphaVPN · VPN подключён")
            .setContentText(line)
            .setStyle(Notification.BigTextStyle().bigText("$line\n$detail"))
            .setSubText("Защищённое соединение")
            .setCategory(Notification.CATEGORY_SERVICE)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPriority(Notification.PRIORITY_LOW)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(contentPendingIntent)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Отключить", stopPendingIntent)
            .build()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (manager.getNotificationChannel(NOTIFICATION_CHANNEL) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(NOTIFICATION_CHANNEL, "AlphaVPN — подключение", NotificationManager.IMPORTANCE_LOW).apply {
                        description = "Состояние VPN, скорость и трафик текущей сессии"
                        setShowBadge(false)
                    }
                )
            }
        }
    }

    private fun formatRate(value: Long): String = "${formatBytes(value)}/с"

    private fun formatBytes(value: Long): String {
        val amount = value.coerceAtLeast(0L).toDouble()
        return when {
            amount >= 1024.0 * 1024.0 * 1024.0 -> String.format(Locale.getDefault(), "%.2f ГБ", amount / (1024.0 * 1024.0 * 1024.0))
            amount >= 1024.0 * 1024.0 -> String.format(Locale.getDefault(), "%.1f МБ", amount / (1024.0 * 1024.0))
            amount >= 1024.0 -> String.format(Locale.getDefault(), "%.0f КБ", amount / 1024.0)
            else -> String.format(Locale.getDefault(), "%d Б", value.coerceAtLeast(0L))
        }
    }

    private fun stopTrafficMonitoring() {
        trafficMonitoring = false
        trafficHandler.removeCallbacks(trafficTick)
        currentRxRate = 0L
        currentTxRate = 0L
    }

    private fun stopVpn(error: String?) {
        if (running) AppEventLog.record(this, "VPN", if (error == null) "VPN отключён" else "VPN остановлен с ошибкой: $error")
        stopTrafficMonitoring()
        try { TProxyService.TProxyStopService() } catch (_: Throwable) { }
        XrayCore.stop()
        try { tun?.close() } catch (_: Exception) { }
        tun = null
        tunInterfaceName = null
        running = false
        publish(false, error)
        if (foregroundStarted) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            foregroundStarted = false
        }
        stopSelf()
    }

    override fun onRevoke() { stopVpn(null) }
    override fun onDestroy() { if (running || foregroundStarted) stopVpn(null); super.onDestroy() }

    private fun publish(state: Boolean, error: String?) {
        running = state
        Handler(Looper.getMainLooper()).post { listener?.invoke(state, error) }
    }

    companion object {
        const val ACTION_START = "com.alphavpn.app.START"
        const val ACTION_STOP = "com.alphavpn.app.STOP"
        const val EXTRA_CONFIG = "config"
        private const val NOTIFICATION_CHANNEL = "alphavpn_vpn_session"
        private const val NOTIFICATION_ID = 3301
        @Volatile var running = false
        var listener: ((Boolean, String?) -> Unit)? = null
    }
}
