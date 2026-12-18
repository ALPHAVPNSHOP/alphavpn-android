package com.alphavpn.app

import android.app.Activity
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.content.Intent
import android.net.VpnService
import android.util.Log
import androidx.annotation.NonNull
import com.startapp.sdk.adsbase.StartAppSDK
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var methods: MethodChannel? = null
    private var events: EventChannel.EventSink? = null
    private var pendingConfig: String? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methods = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "alphavpn/native")
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "alphavpn/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                events = sink
                // EventChannel subscribers may attach after the VPN connected event.
                // Always send the current service state immediately.
                sink?.success(mapOf("connected" to AlphaVpnService.running, "connecting" to AlphaVpnService.starting))
            }
            override fun onCancel(arguments: Any?) { events = null }
        })
        AlphaVpnService.listener = { state, message ->
            runOnUiThread { events?.success(mapOf("connected" to state, "connecting" to false, "error" to message)) }
        }
        // Installer statuses arrive on a broadcast receiver, possibly after this activity is gone.
        UpdateInstaller.listener = { event, payload ->
            runOnUiThread { methods?.invokeMethod(event, payload) }
        }
        methods?.setMethodCallHandler { call, result ->
            when (call.method) {
                "request_notification_permission" -> {
                    if (Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_POST_NOTIFICATIONS)
                    }
                    result.success(true)
                }
                "bootstrap" -> result.success(NativeApi.bootstrap(this))
                "trial_identifier" -> result.success(NativeApi.trialIdentifier(this))
                "open_support_email" -> {
                    try {
                        startActivity(Intent(Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:alphavpn@bk.ru")))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SUPPORT_EMAIL", "Не найдено приложение для отправки писем", null)
                    }
                }
                "vpn_status" -> result.success(mapOf("connected" to AlphaVpnService.running, "connecting" to AlphaVpnService.starting))
                // Имя оператора нужно статистике транспортов: без него нельзя сказать,
                // что именно режет конкретный оператор.
                "carrier_name" -> {
                    val name = try {
                        val tm = getSystemService(TELEPHONY_SERVICE) as? android.telephony.TelephonyManager
                        tm?.networkOperatorName?.trim().orEmpty()
                    } catch (e: Exception) {
                        ""
                    }
                    result.success(name)
                }
                "theme_get" -> result.success(getSharedPreferences("alphavpn_ui", MODE_PRIVATE).getInt("theme_id", 0))
                "theme_set" -> {
                    val themeId = (call.argument<Number>("theme")?.toInt() ?: 0).coerceIn(0, 8)
                    getSharedPreferences("alphavpn_ui", MODE_PRIVATE).edit().putInt("theme_id", themeId).apply()
                    result.success(true)
                }
                "kill_switch_status" -> {
                    val alwaysOn = android.provider.Settings.Secure.getString(contentResolver, "always_on_vpn_app") == packageName
                    val lockdown = android.provider.Settings.Secure.getString(contentResolver, "always_on_vpn_lockdown") == "1" ||
                        android.provider.Settings.Secure.getString(contentResolver, "lockdown_vpn") == "1"
                    result.success(mapOf("alwaysOn" to alwaysOn, "lockdown" to lockdown, "enabled" to (alwaysOn && lockdown)))
                }
                "open_kill_switch_settings" -> {
                    try {
                        startActivity(Intent(android.provider.Settings.ACTION_VPN_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Exception) { result.error("SETTINGS", "Не удалось открыть настройки VPN Android", null) }
                }
                "logs_get" -> result.success(AppEventLog.read(this))
                "logs_clear" -> { AppEventLog.clear(this); result.success(true) }
                "log_event" -> {
                    AppEventLog.record(this, "UI", call.argument<String>("text") ?: "")
                    result.success(true)
                }
                "session_traffic" -> result.success(NativeApi.sessionTraffic())
                "exit_ip" -> Thread {
                    val value = NativeApi.exitIp()
                    runOnUiThread { result.success(value) }
                }
                "refresh" -> Thread {
                    try { val value = NativeApi.refresh(this); runOnUiThread { result.success(value) } }
                    catch (e: Exception) { runOnUiThread { result.error("API", e.message, null) } }
                }.start()
                "login" -> Thread {
                    try {
                        NativeApi.login(this, call.argument<String>("email") ?: "", call.argument<String>("password") ?: "")
                        runOnUiThread { result.success(true) }
                    } catch (e: Exception) { runOnUiThread { result.error("LOGIN", e.message, null) } }
                }.start()
                "account_identity" -> result.success(NativeApi.accountIdentity(this))
                "ads_available" -> result.success(startAppAppId().isNotEmpty())
                "quests_list" -> Thread {
                    try {
                        val value = NativeApi.quests(this)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("QUESTS", e.message, null) } }
                }.start()
                "quest_claim" -> Thread {
                    try {
                        val value = NativeApi.claimQuest(this, call.argument<String>("quest_id") ?: "")
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("QUEST_CLAIM", e.message, null) } }
                }.start()
                "referral_apply" -> Thread {
                    try {
                        val value = NativeApi.applyReferral(this, call.argument<String>("code") ?: "")
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("REFERRAL", e.message, null) } }
                }.start()
                "take_ref_code" -> {
                    val prefs = getSharedPreferences("alphavpn", MODE_PRIVATE)
                    val code = prefs.getString("pending_ref_code", "").orEmpty()
                    if (code.isNotEmpty()) prefs.edit().remove("pending_ref_code").apply()
                    result.success(code)
                }
                "share_text" -> {
                    try {
                        val text = call.argument<String>("text") ?: ""
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
                        startActivity(Intent.createChooser(send, "Поделиться AlphaVPN").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Exception) { result.error("SHARE", "Не удалось открыть меню «Поделиться»", null) }
                }
                "onboarding_seen" -> result.success(NativeApi.onboardingSeen(this))
                "onboarding_mark_seen" -> { NativeApi.setOnboardingSeen(this); result.success(true) }
                "verification_link" -> {
                    val p = getSharedPreferences("alphavpn", MODE_PRIVATE)
                    val data = intent?.data
                    val fromIntent = data?.scheme == "alphavpn" && data.host == "email-verified"
                    val pending = p.getBoolean("email_verified_pending", false)
                    p.edit().remove("email_verified_pending").apply()
                    if (fromIntent) intent?.data = null
                    result.success(fromIntent || pending)
                }
                "register" -> Thread {
                    try {
                        NativeApi.register(this, call.argument<String>("email") ?: "", call.argument<String>("password") ?: "")
                        runOnUiThread { result.success(true) }
                    } catch (e: Exception) { runOnUiThread { result.error("REGISTER", e.message, null) } }
                }.start()
                "create_order" -> Thread {
                    try {
                        val value = NativeApi.createOrder(
                            this,
                            call.argument<String>("plan_id") ?: "",
                            call.argument<String>("promo") ?: "",
                        )
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("ORDER", e.message, null) } }
                }.start()
                "pay_order" -> Thread {
                    try {
                        val orderId = call.argument<String>("order_id") ?: throw IllegalArgumentException("Не указан заказ")
                        val value = NativeApi.payOrder(this, orderId)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("PAY_ORDER", e.message, null) } }
                }.start()
                "devices" -> Thread {
                    try {
                        val value = NativeApi.devices(this)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("DEVICES", e.message, null) } }
                }.start()
                "device_delete" -> Thread {
                    try {
                        NativeApi.deleteDevice(this, call.argument<String>("hwid") ?: "")
                        runOnUiThread { result.success(true) }
                    } catch (e: Exception) { runOnUiThread { result.error("DEVICE_DELETE", e.message, null) } }
                }.start()
                "forgot_password" -> Thread {
                    try {
                        NativeApi.forgotPassword(call.argument<String>("email") ?: "")
                        runOnUiThread { result.success(true) }
                    } catch (e: Exception) { runOnUiThread { result.error("FORGOT_PASSWORD", e.message, null) } }
                }.start()
                "plans" -> Thread {
                    try {
                        val value = NativeApi.plans()
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("PLANS", e.message, null) } }
                }.start()
                "promo_check" -> Thread {
                    try {
                        val value = NativeApi.promoCheck(call.argument<String>("code") ?: "")
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("PROMO", e.message, null) } }
                }.start()
                "open_web_cabinet" -> Thread {
                    try {
                        val value = NativeApi.openWebCabinet(this)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("WEB_CABINET", e.message, null) } }
                }.start()
                "account_orders" -> Thread {
                    try {
                        val value = NativeApi.accountOrders(this)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("ORDERS", e.message, null) } }
                }.start()
                "check_order" -> Thread {
                    try {
                        val value = NativeApi.checkOrder(this, call.argument<String>("order_id") ?: "")
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("ORDER_STATUS", e.message, null) } }
                }.start()
                "open_payment" -> {
                    try {
                        val raw = call.argument<String>("url") ?: throw IllegalArgumentException("Ссылка оплаты отсутствует")
                        val uri = android.net.Uri.parse(raw)
                        if (uri.scheme != "https" || uri.host.isNullOrBlank()) throw IllegalArgumentException("Недопустимая ссылка оплаты")
                        startActivity(Intent(Intent.ACTION_VIEW, uri))
                        result.success(true)
                    } catch (e: Exception) { result.error("PAYMENT_URL", e.message, null) }
                }
                "guest" -> Thread {
                    try { NativeApi.guest(this); runOnUiThread { result.success(true) } }
                    catch (e: Exception) { runOnUiThread { result.error("GUEST", e.message, null) } }
                }.start()
                "favorites_get" -> result.success(NativeApi.getFavorites(this))
                "favorites_set" -> {
                    val values = call.argument<List<String>>("values") ?: emptyList()
                    NativeApi.saveFavorites(this, values)
                    result.success(true)
                }
                "app_version" -> result.success(NativeApi.appVersion(this))
                "dns_get" -> result.success(NativeApi.dnsServers(this))
                "dns_set" -> {
                    NativeApi.setDnsServers(this, call.argument<String>("value") ?: "")
                    result.success(true)
                }
                "open_url" -> {
                    try {
                        val url = call.argument<String>("url") ?: ""
                        startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("OPEN_URL", "Не удалось открыть ссылку", null)
                    }
                }
                "update_state" -> result.success(mapOf(
                    "canInstall" to UpdateInstaller.canInstall(this),
                    "silent" to UpdateInstaller.isSilentInstallAllowed(this),
                ))
                "update_request_permission" -> {
                    UpdateInstaller.openInstallPermission(this)
                    result.success(true)
                }
                "update_cancel" -> {
                    UpdateInstaller.cancelled = true
                    result.success(true)
                }
                "update_prefetch" -> {
                    val url = call.argument<String>("url") ?: ""
                    val sha = call.argument<String>("sha256") ?: ""
                    result.success(true)
                    if (url.isNotBlank() && UpdateInstaller.isOnWifi(this)) Thread {
                        try {
                            UpdateInstaller.download(this, url, sha) { done, total ->
                                runOnUiThread {
                                    methods?.invokeMethod("update_progress", mapOf("done" to done, "total" to total))
                                }
                            }
                        } catch (e: Exception) { Log.w("AlphaVPN-Update", "prefetch failed", e) }
                    }.start()
                }
                "update_last_result" -> result.success(UpdateInstaller.takeResult(this))
                "update_install" -> {
                    val url = call.argument<String>("url") ?: ""
                    val sha = call.argument<String>("sha256") ?: ""
                    if (url.isBlank()) {
                        result.error("UPDATE_URL", "Нет ссылки на обновление", null)
                    } else {
                        result.success(true)
                        Thread {
                            try {
                                UpdateInstaller.installCachedOrDownloaded(this, url, sha) { done, total ->
                                    runOnUiThread {
                                        methods?.invokeMethod("update_progress", mapOf("done" to done, "total" to total))
                                    }
                                }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    methods?.invokeMethod(
                                        "update_error",
                                        mapOf("message" to (e.message ?: "Не удалось скачать обновление")),
                                    )
                                }
                            }
                        }.start()
                    }
                }
                "split_apps" -> Thread {
                    try {
                        val value = SplitTunnel.apps(this)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("SPLIT_APPS", e.message, null) } }
                }.start()
                "split_icon" -> Thread {
                    val pkg = call.argument<String>("package") ?: ""
                    val bytes = try { SplitTunnel.icon(this, pkg) } catch (e: Exception) { null }
                    runOnUiThread { result.success(bytes) }
                }.start()
                "split_selected" -> result.success(SplitTunnel.selected(this).toList())
                "split_set" -> {
                    val packages = call.argument<List<String>>("packages") ?: emptyList()
                    result.success(SplitTunnel.save(this, packages).toList())
                }
                "vpn_reconnect" -> Thread {
                    try {
                        val link = getSharedPreferences("alphavpn", MODE_PRIVATE).getString("last_config", null)
                            ?: throw IllegalStateException("Нет сохранённого сервера")
                        NativeApi.disconnect(this)
                        Thread.sleep(900)
                        NativeApi.connect(this, link)
                        runOnUiThread { result.success(true) }
                    } catch (e: Exception) { runOnUiThread { result.error("RECONNECT", e.message, null) } }
                }.start()
                "support_list" -> Thread {
                    try {
                        val value = NativeApi.supportTickets(this)
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("SUPPORT_LIST", e.message, null) } }
                }.start()
                "support_create" -> Thread {
                    try {
                        val value = NativeApi.supportCreate(
                            this,
                            call.argument<String>("subject") ?: "",
                            call.argument<String>("message") ?: "",
                            call.argument<String>("email") ?: "",
                        )
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("SUPPORT_CREATE", e.message, null) } }
                }.start()
                "support_ticket" -> Thread {
                    try {
                        val value = NativeApi.supportTicket(this, call.argument<String>("id") ?: "")
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("SUPPORT_TICKET", e.message, null) } }
                }.start()
                "support_reply" -> Thread {
                    try {
                        val value = NativeApi.supportReply(
                            this,
                            call.argument<String>("id") ?: "",
                            call.argument<String>("message") ?: "",
                        )
                        runOnUiThread { result.success(value) }
                    } catch (e: Exception) { runOnUiThread { result.error("SUPPORT_REPLY", e.message, null) } }
                }.start()
                "ipv6_get" -> result.success(NativeApi.ipv6Enabled(this))
                "ipv6_set" -> {
                    NativeApi.setIpv6(this, call.argument<Boolean>("enabled") == true)
                    result.success(true)
                }
                "battery_status" -> result.success(NativeApi.batteryOptimizationIgnored(this))
                "request_battery_exemption" -> {
                    if (NativeApi.batteryOptimizationIgnored(this)) {
                        result.success(true)
                    } else {
                        try {
                            startActivity(Intent(
                                android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                android.net.Uri.parse("package:$packageName")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            result.success(true)
                        } catch (e: Exception) {
                            try {
                                startActivity(Intent(android.provider.Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            } catch (_: Exception) { }
                            result.success(false)
                        }
                    }
                }
                "auto_connect_get" -> result.success(NativeApi.autoConnectEnabled(this))
                "auto_connect_set" -> {
                    NativeApi.setAutoConnect(this, call.argument<Boolean>("enabled") == true)
                    result.success(true)
                }
                "logout" -> { NativeApi.logout(this); result.success(true) }
                "disconnect" -> { AppEventLog.record(this, "VPN", "Запрошено отключение"); NativeApi.disconnect(this); result.success(true) }
                "connect" -> {
                    try {
                        val link = call.argument<String>("link") ?: throw IllegalArgumentException("Сервер не выбран")
                        AppEventLog.record(this, "VPN", "Запрошено подключение")
                        val config = XrayConfig.build(link)
                        val permission = VpnService.prepare(this)
                        if (permission != null) {
                            pendingConfig = config
                            startActivityForResult(permission, REQUEST_VPN)
                            result.success("permission_required")
                        } else {
                            NativeApi.connect(this, config)
                            result.success("started")
                        }
                    } catch (e: Exception) { AppEventLog.record(this, "ОШИБКА", "Ошибка запроса VPN: ${e.javaClass.simpleName}"); result.error("VPN", e.message, null) }
                }
                "ping_server" -> Thread {
                    try {
                        val link = call.argument<String>("link") ?: throw IllegalArgumentException("Сервер не выбран")
                        // Reuse the production VLESS parser so the probe targets the exact
                        // host and port that Xray will connect to.
                        val config = org.json.JSONObject(XrayConfig.build(link))
                        val endpoint = config.getJSONArray("outbounds").getJSONObject(0)
                            .getJSONObject("settings").getJSONArray("vnext").getJSONObject(0)
                        val host = endpoint.getString("address")
                        val port = endpoint.getInt("port")
                        val startedAt = System.nanoTime()
                        java.net.Socket().use { socket ->
                            socket.connect(java.net.InetSocketAddress(host, port), 3500)
                        }
                        val elapsedMs = ((System.nanoTime() - startedAt) / 1_000_000L).coerceAtLeast(1L).toInt()
                        runOnUiThread { result.success(elapsedMs) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("PING_SERVER", "Не удалось связаться с выбранным сервером: ${e.message ?: "тайм-аут"}", null) }
                    }
                }.start()
                "probe_server" -> Thread {
                    try {
                        val link = call.argument<String>("link") ?: throw IllegalArgumentException("Сервер не выбран")
                        // TCP connect only proves the port is open; Reality can accept
                        // the socket and still drop the session. So run real traffic
                        // through Xray and report what actually came back.
                        // A starting tunnel owns the Xray core; restarting it here
                        // would drop the user's connection mid-handshake.
                        if (AlphaVpnService.starting && !AlphaVpnService.running) {
                            var waited = 0
                            while (!AlphaVpnService.running && waited < 3000) {
                                Thread.sleep(200)
                                waited += 200
                            }
                        }
                        if (AlphaVpnService.running) {
                            val ms = probeThroughSocks(XrayConfig.SOCKS_PORT, 6000)
                            runOnUiThread { result.success(mapOf("ok" to true, "ms" to ms, "mode" to "tunnel")) }
                        } else {
                            XrayCore.start(applicationContext, XrayConfig.build(link))
                            try {
                                var ms = -1
                                var lastError: Exception? = null
                                for (attempt in 1..3) {
                                    try { ms = probeThroughSocks(XrayConfig.SOCKS_PORT, 6000); break }
                                    catch (e: Exception) { lastError = e; Thread.sleep(300) }
                                }
                                if (ms < 0) throw lastError ?: IllegalStateException("Сервер не отвечает")
                                runOnUiThread { result.success(mapOf("ok" to true, "ms" to ms, "mode" to "probe")) }
                            } finally {
                                // The user may have pressed Connect mid-probe; in
                                // that case the service owns the core now.
                                if (!AlphaVpnService.running && !AlphaVpnService.starting) XrayCore.stop()
                            }
                        }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("PROBE_SERVER", e.message ?: "Сервер не отвечает", null) }
                    }
                }.start()
                "prove_sites" -> Thread {
                    try {
                        // Приложение исключено из своего же туннеля, поэтому прямой
                        // запрос из Dart показал бы доступ оператора, а не VPN.
                        if (AlphaVpnService.starting && !AlphaVpnService.running) {
                            var waited = 0
                            while (!AlphaVpnService.running && waited < 3000) {
                                Thread.sleep(200)
                                waited += 200
                            }
                        }
                        if (!AlphaVpnService.running) {
                            runOnUiThread { result.success(mapOf("ok" to false, "error" to "not_connected")) }
                            return@Thread
                        }
                        val timeoutMs = call.argument<Number>("timeout_ms")?.toInt() ?: 6000
                        val targets = (call.argument<List<*>>("targets") ?: emptyList<Any>())
                            .mapNotNull { it as? Map<*, *> }
                        val proxy = java.net.Proxy(
                            java.net.Proxy.Type.SOCKS,
                            java.net.InetSocketAddress("127.0.0.1", XrayConfig.SOCKS_PORT)
                        )
                        val results = targets.map { target ->
                            val name = target["name"]?.toString().orEmpty()
                            val url = target["url"]?.toString().orEmpty()
                            val startedAt = System.nanoTime()
                            var ok = false
                            var code = 0
                            if (url.isNotEmpty()) {
                                var conn: java.net.HttpURLConnection? = null
                                try {
                                    conn = java.net.URL(url).openConnection(proxy) as java.net.HttpURLConnection
                                    conn.connectTimeout = timeoutMs
                                    conn.readTimeout = timeoutMs
                                    conn.instanceFollowRedirects = false
                                    conn.requestMethod = "GET"
                                    code = conn.responseCode
                                    ok = code in 100..499
                                } catch (e: Exception) {
                                    ok = false
                                } finally {
                                    conn?.disconnect()
                                }
                            }
                            val ms = ((System.nanoTime() - startedAt) / 1_000_000L).coerceAtLeast(1L).toInt()
                            mapOf("name" to name, "ok" to ok, "ms" to ms, "code" to code)
                        }
                        runOnUiThread { result.success(mapOf("ok" to true, "mode" to "tunnel", "results" to results)) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("PROVE_SITES", e.message ?: "Проверка не удалась", null) }
                    }
                }.start()
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Cold start from a link: remember the subscription before Flutter reads prefs.
        importSubscription(intent?.data)
        captureInviteCode(intent?.data)
        QuestReminder.markOpenedToday(this)
        QuestReminder.schedule(this)
        initAds()
    }

    /** A shared invite link carries the friend's referral code; the quests page applies it. */
    private fun captureInviteCode(uri: android.net.Uri?): Boolean {
        if (uri?.scheme != "alphavpn" || uri.host != "ref") return false
        val code = uri.getQueryParameter("code")?.trim().orEmpty()
        if (!code.matches(Regex("[A-Za-z0-9]{4,16}"))) return false
        getSharedPreferences("alphavpn", MODE_PRIVATE).edit().putString("pending_ref_code", code.lowercase()).apply()
        return true
    }

    private fun importSubscription(uri: android.net.Uri?): Boolean {
        if (uri?.scheme != "alphavpn" || uri.host != "add") return false
        val url = uri.getQueryParameter("url")?.trim().orEmpty()
        val code = uri.getQueryParameter("code")?.trim().orEmpty()
        val hasUrl = url.startsWith("https://") || url.startsWith("http://")
        if (!hasUrl && code.isEmpty()) return false
        if (hasUrl) {
            getSharedPreferences("alphavpn", MODE_PRIVATE).edit()
                .putString("imported_sub_url", url).apply()
            AppEventLog.record(this, "ПОДПИСКА", "Подписка добавлена из личного кабинета")
            events?.success(mapOf("importedSubscription" to url))
        }
        if (code.isNotEmpty()) linkAccount(code)
        return true
    }

    /** Exchange the cabinet's one-time code for a real session so the app shows the account. */
    private fun linkAccount(code: String) {
        Thread {
            try {
                NativeApi.loginWithCode(this, code)
                AppEventLog.record(this, "ВХОД", "Вход в аккаунт по кнопке из личного кабинета")
                runOnUiThread { events?.success(mapOf("accountLinked" to true)) }
            } catch (e: Exception) {
                runOnUiThread { events?.success(mapOf("importError" to (e.message ?: "Не удалось войти в аккаунт"))) }
            }
        }.start()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val data = intent.data
        if (data?.scheme == "alphavpn" && data.host == "email-verified") {
            getSharedPreferences("alphavpn", MODE_PRIVATE).edit()
                .putBoolean("email_verified_pending", true).apply()
            events?.success(mapOf("emailVerified" to true))
        }
        if (importSubscription(data)) intent.data = null
        if (captureInviteCode(data)) {
            intent.data = null
            events?.success(mapOf("inviteCode" to true))
        }
        QuestReminder.markOpenedToday(this)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_VPN) {
            if (resultCode == Activity.RESULT_OK) {
                pendingConfig?.let {
                    NativeApi.connect(this, it)
                    events?.success(mapOf("connected" to false, "connecting" to true))
                }
            } else {
                AppEventLog.record(this, "ОШИБКА", "Пользователь не предоставил разрешение Android на VPN")
                events?.success(mapOf("connected" to false, "error" to "Разрешение на VPN не предоставлено"))
            }
            pendingConfig = null
        }
    }

    /** Start.io App ID from the manifest placeholder; empty when the build has none. */
    /**
     * aapt stores a numeric android:value as an int, so getString alone returns null and the SDK
     * never initializes. Read whatever type the manifest ended up with.
     */
    private fun startAppAppId(): String = try {
        val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
        val value = when (val raw = info.metaData?.get("com.startapp.sdk.APPLICATION_ID")) {
            is Int -> raw.toString()
            is Long -> raw.toString()
            is String -> raw
            else -> ""
        }.trim()
        if (value == "0") "" else value
    } catch (e: Exception) { "" }

    /** Initialize Start.io explicitly: the SDK's auto-init reads the manifest value itself. */
    private fun initAds() {
        val appId = startAppAppId()
        if (appId.isEmpty()) {
            Log.w("AlphaVPN", "Start.io App ID is missing, ads stay disabled")
            return
        }
        try {
            StartAppSDK.init(applicationContext, appId, false)
        } catch (e: Throwable) {
            Log.w("AlphaVPN", "Start.io init failed: " + e.message)
        }
    }

    /** Real end-to-end check: an HTTP request through Xray's local SOCKS port. */
    private fun probeThroughSocks(port: Int, timeoutMs: Int): Int {
        val proxy = java.net.Proxy(java.net.Proxy.Type.SOCKS, java.net.InetSocketAddress("127.0.0.1", port))
        val conn = java.net.URL("https://cp.cloudflare.com/generate_204")
            .openConnection(proxy) as java.net.HttpURLConnection
        conn.connectTimeout = timeoutMs
        conn.readTimeout = timeoutMs
        conn.instanceFollowRedirects = false
        conn.requestMethod = "GET"
        val startedAt = System.nanoTime()
        try {
            val code = conn.responseCode
            if (code != 204 && code != 200) throw IllegalStateException("HTTP $code")
        } finally {
            conn.disconnect()
        }
        return ((System.nanoTime() - startedAt) / 1_000_000L).coerceAtLeast(1L).toInt()
    }

    companion object {
        private const val REQUEST_VPN = 7412
        private const val REQUEST_POST_NOTIFICATIONS = 7413
    }
}
