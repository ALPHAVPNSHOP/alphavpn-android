package com.alphavpn.app

import hev.htproxy.TProxyService

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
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
    private var activeConfig: String? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var networkWatchStartedAt = 0L
    private var lastTrafficSource: String? = null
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
    private var lastActivityAt = 0L
    private var lastAutoReportAt = 0L
    private var lastPresenceAt = 0L

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                AppEventLog.record(this, "VPN", "Остановка по команде: ${intent.getStringExtra(EXTRA_SOURCE) ?: "неизвестно"}")
                stopVpn(null)
            }
            ACTION_START -> {
                // startService() returns before the tunnel is established. Ignore extra
                // taps/commands during that window instead of starting Xray/TProxy twice.
                if (running || starting) {
                    AppEventLog.record(this, "VPN", "Повторный запуск проигнорирован: подключение уже выполняется")
                    return START_NOT_STICKY
                }
                starting = true
                AppEventLog.record(this, "VPN", "Старт сервиса: ${intent.getStringExtra(EXTRA_SOURCE) ?: "неизвестно"}")
                try {
                    ensureNotificationChannel()
                    startForeground(NOTIFICATION_ID, buildNotification("Подключаемся…", "Запуск VPN-туннеля"))
                    foregroundStarted = true
                    VpnWidget.refresh(this)
                    val config = intent.getStringExtra(EXTRA_CONFIG)
                    if (config == null) {
                        stopVpn("Отсутствует конфигурация")
                    } else {
                        // Xray start-up blocks; keeping it off the main thread avoids an ANR.
                        Thread {
                            try { startVpn(config) } catch (e: Throwable) { stopVpn(e.javaClass.simpleName) }
                        }.start()
                        trafficHandler.postDelayed(tunnelWatchdog, TUNNEL_TIMEOUT_MS)
                    }
                } catch (e: Throwable) {
                    AppEventLog.record(this, "ОШИБКА", "Не удалось запустить уведомление VPN: ${e.javaClass.simpleName}")
                    stopVpn(e.javaClass.simpleName)
                }
            }
            ACTION_RESTART -> restartTunnel()
        }
        return START_NOT_STICKY
    }

    private fun startVpn(config: String) {
        if (running) return
        activeConfig = config
        AppEventLog.record(this, "VPN", "Начато подключение")
        try {
            CrashLog.step("xray-start")
            // Порт берём из самого конфига: при перезапуске конфиг может быть
            // собран с другим портом, и прослойка должна слушать именно его.
            val socksPort = XrayConfig.portOf(config)
            XrayConfig.SOCKS_PORT = socksPort
            val coreStarted = XrayCore.start(this, config)
            AppEventLog.record(this, "ЯДРО", "порт $socksPort, запуск: ${if (coreStarted) "ок" else "ошибка"}")

            val builder = Builder()
                .setSession("ALPHAVPN")
                // MTU обязан совпадать с тем, что объявлено прослойке hev. При 8500
                // ядро выбрасывало крупные пакеты из TUN: мелкие ответы проходили,
                // а TLS-рукопожатие и видео вставали через несколько секунд.
                .setMtu(TUN_MTU)
                .addAddress("198.18.0.1", 30)
                .addRoute("0.0.0.0", 0)
                // Kill Switch: блокировать весь трафик при обрыве туннеля
                .setBlocking(true)
            // Через туннель идут только отмеченные приложения. Сам AlphaVPN в список не попадает,
            // поэтому его сокеты к серверу остаются снаружи.
            val splitPackages = SplitTunnel.selected(this)
            if (splitPackages.isEmpty()) {
                // Ничего не отмечено — значит через VPN идёт всё, иначе туннель остался бы пустым.
                builder.addDisallowedApplication(packageName)
            } else {
                splitPackages.forEach { pkg ->
                    try {
                        builder.addAllowedApplication(pkg)
                    } catch (_: Exception) {
                        // The package may have been uninstalled since it was selected.
                    }
                }
            }
            // DNS is managed from the admin panel; fall back to public resolvers.
            val dnsServers = getSharedPreferences("alphavpn", MODE_PRIVATE)
                .getString("dns_servers", null)
                ?.split(',')
                ?.map { it.trim() }
                ?.filter { it.isNotEmpty() }
                ?.take(4)
                ?.ifEmpty { null }
                ?: listOf("1.1.1.1", "8.8.8.8")
            dnsServers.forEach { builder.addDnsServer(it) }
            // IPv6 only when the operator's servers route it; otherwise v6 stays blocked.
            val ipv6 = getSharedPreferences("alphavpn", MODE_PRIVATE).getBoolean("ipv6_enabled", false)
            if (ipv6) builder.addAddress("fd00::1", 128).addRoute("::", 0)

            CrashLog.step("establish")
            val pfd = builder.establish() ?: throw IllegalStateException("VPN не разрешён системой")
            tun = pfd
            tunInterfaceName = findTunInterfaceName()

            val yml = File(filesDir, "hev.yml")
            // Лог TUN-прослойки: без него не видно, теряется ли трафик внутри телефона.
            val hevLog = File(filesDir, "hev.log")
            hevLog.delete()
            File(filesDir, "xray.log").delete()
            val realMtu = tunMtu(tunInterfaceName)
            AppEventLog.record(this, "СЕТЬ", "MTU TUN: $realMtu, для hev: $TUN_MTU")
            yml.writeText(
                "tunnel:\n  mtu: $TUN_MTU\n  ipv4: 198.18.0.1\n" +
                (if (ipv6) "  ipv6: 'fd00::1'\n" else "") +
                // pipeline выключен: ускорение рукопожатия ломает часть соединений.
                "socks5:\n  port: $socksPort\n  address: 127.0.0.1\n  udp: 'udp'\n" +
                // Только логирование: остальные параметры из рабочей версии 2.0.7 не трогаем.
                "misc:\n  log-level: info\n  log-file: ${hevLog.absolutePath}\n"
            )
            CrashLog.step("hev-start")
            TProxyService.TProxyStartService(yml.absolutePath, pfd.fd)
            running = true
            connectedSince = System.currentTimeMillis()
            trafficHandler.removeCallbacks(tunnelWatchdog)
            // Отчёт всегда, независимо от того, идёт ли трафик: иначе о поломке
            // узнаём только по словам пользователя.
            trafficHandler.removeCallbacks(postConnectReport)
            trafficHandler.postDelayed(postConnectReport, 12_000L)
            beginTrafficMonitoring()
            watchNetwork()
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

    private fun tunMtu(name: String?): Int = try {
        if (name == null) TUN_MTU else java.net.NetworkInterface.getByName(name)?.mtu ?: TUN_MTU
    } catch (_: Throwable) {
        TUN_MTU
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
        lastActivityAt = previousSampleAt
        currentRxRate = 0L
        currentTxRate = 0L
        sessionRx = 0L
        sessionTx = 0L
        lastTrafficSource = null
        trafficMonitoring = true
        trafficHandler.removeCallbacks(trafficTick)
        trafficHandler.post(trafficTick)
    }

    /** Сразу после подключения отправляет срез журналов: ядро, TUN, конфиг. */
    private val postConnectReport = Runnable {
        if (!running) return@Runnable
        Thread {
            val self = runCatching { NativeApi.selfTest(this@AlphaVpnService) }
                .getOrElse { "самопроверка не прошла: ${it.message ?: it.javaClass.simpleName}" }
            val verdict = try {
                val value = NativeApi.speedTest(2_000_000)
                "после подключения: ${value["mbps"]} Мбит/с; $self"
            } catch (e: Throwable) {
                "после подключения: ${e.message ?: e.javaClass.simpleName}; $self"
            }
            runCatching { NativeApi.reportDiagnostics(this@AlphaVpnService, verdict) }
        }.start()
    }

    /** Fails the session instead of leaving the UI stuck on "Подключаемся…". */
    private val tunnelWatchdog = Runnable {
        if (starting && !running) {
            AppEventLog.record(this, "ОШИБКА", "Туннель не поднялся за 20 секунд")
            stopVpn("Не удалось подключиться за 20 секунд")
        }
    }

    private val trafficTick = object : Runnable {
        override fun run() {
            if (!trafficMonitoring || !running) return
            val counters = readTunCounters()
            val now = SystemClock.elapsedRealtime()
            if (counters != null) {
                val rx = counters.first
                val tx = counters.second
                if (rx != previousRx || tx != previousTx) lastActivityAt = now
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
            // Туннель поднят, а байты не идут: собираем журналы и пробу сами,
            // иначе причина видна только пользователю и только на словах.
            // Медленный ручеёк пакетов — тоже простой: считаем по скорости, а не по факту байт.
            // Сердцебиение туннеля: по нему в админке видно, что устройство на связи.
            if (now - lastPresenceAt > PRESENCE_INTERVAL_MS) {
                lastPresenceAt = now
                sendPresence(true)
            }
            val idle = lastActivityAt > 0 && now - lastActivityAt > 20_000L && currentRxRate < 2048L
            if (idle && now - lastAutoReportAt > 600_000L) {
                lastAutoReportAt = now
                val silent = (now - lastActivityAt) / 1000
                AppEventLog.record(this@AlphaVpnService, "ТРАФИК", "Нет трафика ${silent} с при поднятом туннеле")
                Thread {
                    val verdict = try {
                        val value = NativeApi.speedTest(2_000_000)
                        "stall ${silent} с, проба ${value["mbps"]} Мбит/с (${value["probe"]})"
                    } catch (e: Throwable) {
                        "stall ${silent} с, проба не прошла: ${e.message ?: e.javaClass.simpleName}"
                    }
                    runCatching { NativeApi.reportDiagnostics(this@AlphaVpnService, verdict) }
                }.start()
            }
            liveSessionRx = sessionRx
            liveSessionTx = sessionTx
            liveRxRate = currentRxRate
            liveTxRate = currentTxRate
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
            val interfaces = NetworkInterface.getNetworkInterfaces() ?: return null
            while (interfaces.hasMoreElements()) {
                val network = interfaces.nextElement()
                val hasTunnelAddress = network.inetAddresses.toList().any {
                    it.hostAddress?.substringBefore("%") == "198.18.0.1"
                }
                if (hasTunnelAddress) return network.name
            }
            null
        } catch (_: Exception) { null }
    }

    private fun readSysfsCounters(name: String): Pair<Long, Long>? {
        return try {
            val root = File("/sys/class/net/$name/statistics")
            val rx = File(root, "rx_bytes").readText().trim().toLongOrNull() ?: return null
            val tx = File(root, "tx_bytes").readText().trim().toLongOrNull() ?: return null
            Pair(rx, tx)
        } catch (_: Exception) { null }
    }

    private fun readProcCounters(preferredName: String?): Pair<Long, Long>? {
        return try {
            val entries = mutableListOf<Pair<String, Pair<Long, Long>>>()
            File("/proc/net/dev").forEachLine { line ->
                val separator = line.indexOf(':')
                if (separator > 0) {
                    val name = line.substring(0, separator).trim()
                    val values = line.substring(separator + 1).trim().split(Regex("\\s+"))
                    if (values.size >= 9) {
                        val rx = values[0].toLongOrNull()
                        val tx = values[8].toLongOrNull()
                        if (rx != null && tx != null) entries += name to Pair(rx, tx)
                    }
                }
            }
            val exact = preferredName?.let { name -> entries.firstOrNull { it.first == name } }
            val tunnels = entries.filter { it.first.matches(Regex("(tun|vpn)[0-9]+")) }
            val aggregate = if (tunnels.isEmpty()) null else Pair(
                tunnels.sumOf { it.second.first },
                tunnels.sumOf { it.second.second }
            )
            when {
                exact == null -> aggregate
                aggregate == null -> exact.second
                else -> Pair(
                    maxOf(exact.second.first, aggregate.first),
                    maxOf(exact.second.second, aggregate.second)
                )
            }
        } catch (_: Exception) { null }
    }

    private fun readTunCounters(): Pair<Long, Long>? {
        return try {
            val interfaceName = tunInterfaceName ?: findTunInterfaceName()?.also { tunInterfaceName = it }
            val sysfs = interfaceName?.let { readSysfsCounters(it) }
            val proc = readProcCounters(interfaceName)
            if (sysfs != null || proc != null) {
                val counters = when {
                    sysfs == null -> proc!!
                    proc == null -> sysfs
                    else -> Pair(maxOf(sysfs.first, proc.first), maxOf(sysfs.second, proc.second))
                }
                val source = when {
                    sysfs != null && proc != null -> "sysfs+proc:$interfaceName"
                    sysfs != null -> "sysfs:$interfaceName"
                    interfaceName != null -> "proc:$interfaceName"
                    else -> "proc:tun*"
                }
                if (lastTrafficSource != source) {
                    lastTrafficSource = source
                    AppEventLog.record(this, "ТРАФИК", "Счётчики получены: $source")
                }
                return counters
            }

            // TrafficStats often reports zero for VPN interfaces on Android OEM builds.
            // Treat zero as unavailable so it cannot mask the kernel counters fallback.
            if (interfaceName != null) {
                val rx = TrafficStats.getRxBytes(interfaceName)
                val tx = TrafficStats.getTxBytes(interfaceName)
                if (rx > 0L || tx > 0L) {
                    if (lastTrafficSource != "traffic-stats:$interfaceName") {
                        lastTrafficSource = "traffic-stats:$interfaceName"
                        AppEventLog.record(this, "ТРАФИК", "Счётчики получены через TrafficStats: $interfaceName")
                    }
                    return Pair(rx, tx)
                }
            }
            if (lastTrafficSource != "unavailable") {
                lastTrafficSource = "unavailable"
                AppEventLog.record(this, "ТРАФИК", "Счётчики TUN недоступны; проверьте /sys/class/net и /proc/net/dev")
            }
            null
        } catch (e: Exception) {
            if (lastTrafficSource != "error") {
                lastTrafficSource = "error"
                AppEventLog.record(this, "ТРАФИК", "Ошибка чтения счётчиков: ${e.javaClass.simpleName}")
            }
            null
        }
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
        val restartIntent = Intent(this, AlphaVpnService::class.java).setAction(ACTION_RESTART)
        val restartPendingIntent = PendingIntent.getService(
            this, 2, restartIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return Notification.Builder(this, NOTIFICATION_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_alphavpn)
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
            .addAction(android.R.drawable.ic_menu_rotate, "Переподключить", restartPendingIntent)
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
        connectedSince = 0L
        liveRxRate = 0L
        liveTxRate = 0L
    }

    /** Отправка не должна влиять на туннель: молча пропускаем любые сбои сети. */
    private fun sendPresence(connected: Boolean) {
        Thread {
            runCatching { NativeApi.reportPresence(this@AlphaVpnService, connected) }
        }.start()
    }

    private fun stopVpn(error: String?) {
        // Без этого в журнале видно только «отключён», но не видно, кто именно снял туннель.
        val caller = Thread.currentThread().stackTrace.drop(3).take(3)
            .joinToString("<") { "${it.methodName}:${it.lineNumber}" }
        AppEventLog.record(this, "VPN", "stopVpn причина=${error ?: "нет"} вызов=$caller")
        stopNetworkWatch()
        trafficHandler.removeCallbacks(tunnelWatchdog)
        if (running) AppEventLog.record(this, "VPN", if (error == null) "VPN отключён" else "VPN остановлен с ошибкой: $error")
        stopTrafficMonitoring()
        try { TProxyService.TProxyStopService() } catch (_: Throwable) { }
        XrayCore.stop()
        try { tun?.close() } catch (_: Exception) { }
        tun = null
        tunInterfaceName = null
        lastTrafficSource = null
        running = false
        starting = false
        lastPresenceAt = 0L
        sendPresence(false)
        publish(false, error)
        VpnWidget.refresh(this)
        if (foregroundStarted) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            foregroundStarted = false
        }
        stopSelf()
    }

    /** Restarts Xray and the TUN after a network switch, keeping the same server config. */
    private fun restartTunnel() {
        val config = activeConfig
        if (config == null) {
            stopVpn("Нет конфигурации для переподключения")
            return
        }
        AppEventLog.record(this, "СЕТЬ", "Перезапуск туннеля после смены сети")
        try { TProxyService.TProxyStopService() } catch (_: Throwable) { }
        XrayCore.stop()
        try { tun?.close() } catch (_: Exception) { }
        tun = null
        tunInterfaceName = null
        lastTrafficSource = null
        running = false
        starting = true
        Thread {
            try { startVpn(config) } catch (e: Throwable) { stopVpn(e.javaClass.simpleName) }
        }.start()
        trafficHandler.postDelayed(tunnelWatchdog, TUNNEL_TIMEOUT_MS)
    }

    /**
     * Re-establishes the tunnel when Android hands over to another network.
     * The callback fires for the current network right after registration, so
     * the first seconds are ignored.
     */
    private fun watchNetwork() {
        stopNetworkWatch()
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()
        val callback = object : ConnectivityManager.NetworkCallback() {
            private var lastRestartAt = 0L
            override fun onAvailable(network: Network) {
                val now = SystemClock.elapsedRealtime()
                if (now - networkWatchStartedAt < 4000L) return
                if (!running || starting) return
                if (now - lastRestartAt < 8000L) return
                // Свой же VPN-интерфейс тоже приходит сюда как сеть с интернетом: без этой
                // проверки туннель перезапускался каждые восемь секунд и рвал соединения.
                val capabilities = manager.getNetworkCapabilities(network) ?: return
                if (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) return
                if (network != manager.activeNetwork) return
                // Пока трафик идёт, смена сети не повод рвать соединения: ядро само
                // переустановит свои сокеты. Перезапуск нужен только мёртвому туннелю.
                // Пока трафик идёт, перезапуск не нужен: ядро само переустановит
                // сокеты. Underlying networks не трогаем — система держит их сама,
                // а ручная подмена ломала маршрут к серверу.
                if (now - lastActivityAt < 8000L) return
                lastRestartAt = now
                restartTunnel()
            }
        }
        try {
            manager.registerNetworkCallback(request, callback)
            networkCallback = callback
            networkWatchStartedAt = SystemClock.elapsedRealtime()
        } catch (_: Exception) { }
    }

    private fun stopNetworkWatch() {
        val callback = networkCallback ?: return
        networkCallback = null
        try {
            (getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager)
                ?.unregisterNetworkCallback(callback)
        } catch (_: Exception) { }
    }

    override fun onCreate() {
        super.onCreate()
        AppEventLog.record(this, "VPN", "Сервис создан, pid=${android.os.Process.myPid()}")
    }

    override fun onRevoke() {
        AppEventLog.record(this, "VPN", "Система отозвала VPN-разрешение")
        stopVpn(null)
    }

    override fun onDestroy() {
        AppEventLog.record(this, "VPN", "Сервис уничтожен, pid=${android.os.Process.myPid()}")
        if (running || foregroundStarted) stopVpn(null)
        super.onDestroy()
    }

    private fun publish(state: Boolean, error: String?) {
        running = state
        starting = false
        requestedAt = 0L
        Handler(Looper.getMainLooper()).post { listener?.invoke(state, error) }
    }

    companion object {
        /**
         * MTU туннеля. У hev это размер окна приёма его собственного стека, а не размер
         * пакета в канале: при 1400 поток дробится и соединения встают (4.1.9-4.9.10).
         */
        private const val TUN_MTU = 8500

        const val ACTION_START = "com.alphavpn.app.START"
        const val ACTION_STOP = "com.alphavpn.app.STOP"
        const val ACTION_RESTART = "com.alphavpn.app.RESTART"
        const val EXTRA_CONFIG = "config"
        const val EXTRA_SOURCE = "source"
        private const val NOTIFICATION_CHANNEL = "alphavpn_vpn_session"
        private const val NOTIFICATION_ID = 3301
        private const val TUNNEL_TIMEOUT_MS = 20_000L
        /** Как часто туннель отмечается на сервере. 5 минут сервер считает признаком «в сети». */
        private const val PRESENCE_INTERVAL_MS = 120_000L
        @Volatile var running = false
        @Volatile var starting = false
        // Момент запроса подключения: нужен только для статуса в UI. Отдельно от
        // starting, потому что по starting сервис отбрасывает повторную команду старта.
        @Volatile var requestedAt = 0L

        fun connectRequested(): Boolean =
            requestedAt > 0L && android.os.SystemClock.elapsedRealtime() - requestedAt < 15_000L
        @Volatile var connectedSince = 0L
        @Volatile var liveSessionRx = 0L
        @Volatile var liveSessionTx = 0L
        @Volatile var liveRxRate = 0L
        @Volatile var liveTxRate = 0L
        var listener: ((Boolean, String?) -> Unit)? = null
    }
}
