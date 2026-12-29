package com.alphavpn.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import com.facebook.react.bridge.Promise
import android.os.Build
import android.Manifest
import android.content.pm.PackageManager
import android.net.VpnService
import android.util.Log
import android.view.HapticFeedbackConstants

/**
 * Мост «нативное ядро ↔ React Native».
 *
 * Тело `when` перенесено из Flutter-версии MainActivity без изменения логики:
 * отличается только способ вернуть результат — Promise вместо MethodChannel.
 * Всё, что требует Activity (разрешения, startActivity, UI-поток), идёт через [Host].
 */
class VpnBridge(private val host: Host) {
    interface Host {
        val ctx: Context
        fun activity(): Activity?
        fun runOnUi(block: () -> Unit)
        fun startActivity(intent: Intent)
        fun startActivityForResult(intent: Intent, code: Int)
        fun requestPermissions(permissions: Array<String>, code: Int)
        fun emit(payload: Map<String, Any?>)
    }

    private val ctx: Context get() = host.ctx
    private var pendingConfig: String? = null
    /** Почта подтверждена ссылкой alphavpn://email-verified, но JS ещё не спросил. */
    private var emailVerifiedFromLink = false

    fun call(method: String, args: Map<String, Any?>, promise: Promise) {
        try {
            dispatch(method, args, promise)
        } catch (e: Exception) {
            promise.reject("NATIVE", e.message ?: e.javaClass.simpleName)
        }
    }

    private fun dispatch(method: String, args: Map<String, Any?>, promise: Promise) {
        when (method) {
            "request_notification_permission" -> {
    if (Build.VERSION.SDK_INT >= 33 &&
        ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
        host.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_POST_NOTIFICATIONS)
    }
    promise.resolveAny(true)
}
"notify_tunnel_drop" -> {
    TunnelNotice.show(ctx)
    promise.resolveAny(true)
}
// Тактильный отклик: интерфейс должен чувствоваться пальцем, а не только глазом.
"haptic" -> {
    val kind = arg<String>(args, "kind") ?: "tap"
    host.runOnUi {
        val view = host.activity()?.window?.decorView
        val constant = when (kind) {
            "success" -> if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS
            "error" -> if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS
            else -> HapticFeedbackConstants.VIRTUAL_KEY
        }
        view?.performHapticFeedback(constant)
    }
    promise.resolveAny(true)
}
"bootstrap" -> promise.resolveAny(NativeApi.bootstrap(ctx))
"trial_identifier" -> promise.resolveAny(NativeApi.trialIdentifier(ctx))
"open_support_email" -> {
    try {
        host.startActivity(Intent(Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:alphavpn@bk.ru")))
        promise.resolveAny(true)
    } catch (e: Exception) {
        promise.reject3("SUPPORT_EMAIL", "Не найдено приложение для отправки писем", null)
    }
}
// Метки старта из JS: без них падение до первого экрана не видно.
// Ссылка последнего узла: по ней интерфейс отмечает выбранный сервер.
"last_link" -> promise.resolveAny(NativeApi.lastLink(ctx))
"boot_ok" -> {
    CrashDump.clear(ctx)
    promise.resolveAny(true)
}
"boot_fail" -> {
    CrashDump.fatal(ctx, arg<String>(args, "message") ?: "падение JS без текста")
    promise.resolveAny(true)
}
"vpn_status" -> promise.resolveAny(mapOf("connected" to AlphaVpnService.running, "connecting" to (AlphaVpnService.starting || AlphaVpnService.connectRequested())))
// Имя оператора нужно статистике транспортов: без него нельзя сказать,
// что именно режет конкретный оператор.
"carrier_name" -> {
    val name = try {
        val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as? android.telephony.TelephonyManager
        tm?.networkOperatorName?.trim().orEmpty()
    } catch (e: Exception) {
        ""
    }
    promise.resolveAny(name)
}
"theme_get" -> promise.resolveAny(ctx.getSharedPreferences("alphavpn_ui", Context.MODE_PRIVATE).getInt("theme_id", 0))
"theme_set" -> {
    val themeId = (arg<Number>(args, "theme")?.toInt() ?: 0).coerceIn(0, 8)
    ctx.getSharedPreferences("alphavpn_ui", Context.MODE_PRIVATE).edit().putInt("theme_id", themeId).apply()
    promise.resolveAny(true)
}
"kill_switch_status" -> {
    val alwaysOn = android.provider.Settings.Secure.getString(ctx.contentResolver, "always_on_vpn_app") == ctx.packageName
    val lockdown = android.provider.Settings.Secure.getString(ctx.contentResolver, "always_on_vpn_lockdown") == "1" ||
        android.provider.Settings.Secure.getString(ctx.contentResolver, "lockdown_vpn") == "1"
    promise.resolveAny(mapOf("alwaysOn" to alwaysOn, "lockdown" to lockdown, "enabled" to (alwaysOn && lockdown)))
}
"open_kill_switch_settings" -> {
    try {
        host.startActivity(Intent(android.provider.Settings.ACTION_VPN_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        promise.resolveAny(true)
    } catch (e: Exception) { promise.reject3("SETTINGS", "Не удалось открыть настройки VPN Android", null) }
}
"logs_get" -> promise.resolveAny(AppEventLog.read(ctx))
"logs_clear" -> { AppEventLog.clear(ctx); promise.resolveAny(true) }
"log_event" -> {
    AppEventLog.record(ctx, "UI", arg<String>(args, "text") ?: "")
    promise.resolveAny(true)
}
"session_traffic" -> promise.resolveAny(NativeApi.sessionTraffic())
"exit_ip" -> Thread {
    val value = NativeApi.exitIp()
    host.runOnUi { promise.resolveAny(value) }
}
"speed_test" -> Thread {
    try {
        val value = NativeApi.speedTest()
        runCatching { NativeApi.reportDiagnostics(ctx, "speed-test ok: ${value["mbps"]} Мбит/с; ${value["probe"]}") }
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Throwable) {
        // Throwable, а не Exception: ошибка вроде NoClassDefFoundError иначе
        // убивает процесс вместо аккуратного сообщения в интерфейсе.
        val text = e.message ?: e.javaClass.simpleName
        runCatching { NativeApi.reportDiagnostics(ctx, "speed-test fail: $text") }
        host.runOnUi { promise.reject3("SPEED", text, null) }
    }
}.start()
"diagnostics_report" -> Thread {
    try {
        val value = NativeApi.reportDiagnostics(ctx, arg<String>(args, "verdict") ?: "manual")
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) {
        host.runOnUi { promise.reject3("DIAG", e.message ?: "Не удалось отправить", null) }
    }
}.start()
"refresh" -> Thread {
    try { val value = NativeApi.refresh(ctx); host.runOnUi { promise.resolveAny(value) } }
    catch (e: Exception) { host.runOnUi { promise.reject3("API", e.message, null) } }
}.start()
"login" -> Thread {
    try {
        NativeApi.login(ctx, arg<String>(args, "email") ?: "", arg<String>(args, "password") ?: "")
        host.runOnUi { promise.resolveAny(true) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("LOGIN", e.message, null) } }
}.start()
"account_identity" -> promise.resolveAny(NativeApi.accountIdentity(ctx))
"referral_apply" -> Thread {
    try {
        val value = NativeApi.applyReferral(ctx, arg<String>(args, "code") ?: "")
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("REFERRAL", e.message, null) } }
}.start()
"push_pending" -> Thread {
    try {
        val value = NativeApi.pushPending(ctx)
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.resolveAny(emptyList<Any?>()) } }
}.start()
"push_seen" -> Thread {
    try {
        val ids = (arg<List<Any?>>(args, "ids") ?: emptyList()).mapNotNull { (it as? Number)?.toInt() }
        NativeApi.pushSeen(ctx, ids)
        host.runOnUi { promise.resolveAny(true) }
    } catch (e: Exception) { host.runOnUi { promise.resolveAny(false) } }
}.start()
"take_ref_code" -> {
    val prefs = ctx.getSharedPreferences("alphavpn", Context.MODE_PRIVATE)
    val code = prefs.getString("pending_ref_code", "").orEmpty()
    if (code.isNotEmpty()) prefs.edit().remove("pending_ref_code").apply()
    promise.resolveAny(code)
}
"share_text" -> {
    try {
        val text = arg<String>(args, "text") ?: ""
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        host.startActivity(Intent.createChooser(send, "Поделиться AlphaVPN").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        promise.resolveAny(true)
    } catch (e: Exception) { promise.reject3("SHARE", "Не удалось открыть меню «Поделиться»", null) }
}
"onboarding_seen" -> promise.resolveAny(NativeApi.onboardingSeen(ctx))
"onboarding_mark_seen" -> { NativeApi.setOnboardingSeen(ctx); promise.resolveAny(true) }
"verification_link" -> {
    val prefs = ctx.getSharedPreferences("alphavpn", Context.MODE_PRIVATE)
    val pending = prefs.getBoolean("email_verified_pending", false)
    prefs.edit().remove("email_verified_pending").apply()
    val verified = emailVerifiedFromLink || pending
    emailVerifiedFromLink = false
    promise.resolveAny(verified)
}
"register" -> Thread {
    try {
        NativeApi.register(ctx, arg<String>(args, "email") ?: "", arg<String>(args, "password") ?: "")
        host.runOnUi { promise.resolveAny(true) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("REGISTER", e.message, null) } }
}.start()
"create_order" -> Thread {
    try {
        val value = NativeApi.createOrder(
            ctx,
            arg<String>(args, "plan_id") ?: "",
            arg<String>(args, "promo") ?: "",
        )
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("ORDER", e.message, null) } }
}.start()
"pay_order" -> Thread {
    try {
        val orderId = arg<String>(args, "order_id") ?: throw IllegalArgumentException("Не указан заказ")
        val value = NativeApi.payOrder(ctx, orderId)
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("PAY_ORDER", e.message, null) } }
}.start()
"devices" -> Thread {
    try {
        val value = NativeApi.devices(ctx)
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("DEVICES", e.message, null) } }
}.start()
"device_delete" -> Thread {
    try {
        NativeApi.deleteDevice(ctx, arg<String>(args, "hwid") ?: "")
        host.runOnUi { promise.resolveAny(true) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("DEVICE_DELETE", e.message, null) } }
}.start()
"forgot_password" -> Thread {
    try {
        NativeApi.forgotPassword(arg<String>(args, "email") ?: "")
        host.runOnUi { promise.resolveAny(true) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("FORGOT_PASSWORD", e.message, null) } }
}.start()
"plans" -> Thread {
    try {
        val value = NativeApi.plans()
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("PLANS", e.message, null) } }
}.start()
"promo_check" -> Thread {
    try {
        val value = NativeApi.promoCheck(arg<String>(args, "code") ?: "")
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("PROMO", e.message, null) } }
}.start()
"open_web_cabinet" -> Thread {
    try {
        val value = NativeApi.openWebCabinet(ctx)
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("WEB_CABINET", e.message, null) } }
}.start()
"account_orders" -> Thread {
    try {
        val value = NativeApi.accountOrders(ctx)
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("ORDERS", e.message, null) } }
}.start()
"check_order" -> Thread {
    try {
        val value = NativeApi.checkOrder(ctx, arg<String>(args, "order_id") ?: "")
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("ORDER_STATUS", e.message, null) } }
}.start()
"open_payment" -> {
    try {
        val raw = arg<String>(args, "url") ?: throw IllegalArgumentException("Ссылка оплаты отсутствует")
        val uri = android.net.Uri.parse(raw)
        if (uri.scheme != "https" || uri.host.isNullOrBlank()) throw IllegalArgumentException("Недопустимая ссылка оплаты")
        host.startActivity(Intent(Intent.ACTION_VIEW, uri))
        promise.resolveAny(true)
    } catch (e: Exception) { promise.reject3("PAYMENT_URL", e.message, null) }
}
"guest" -> Thread {
    try { NativeApi.guest(ctx); host.runOnUi { promise.resolveAny(true) } }
    catch (e: Exception) { host.runOnUi { promise.reject3("GUEST", e.message, null) } }
}.start()
"favorites_get" -> promise.resolveAny(NativeApi.getFavorites(ctx))
"favorites_set" -> {
    val values = (args["values"] as? List<*>)?.map { it.toString() } ?: emptyList()
    NativeApi.saveFavorites(ctx, values)
    promise.resolveAny(true)
}
"app_version" -> promise.resolveAny(NativeApi.appVersion(ctx))
"dns_get" -> promise.resolveAny(NativeApi.dnsServers(ctx))
"dns_set" -> {
    NativeApi.setDnsServers(ctx, arg<String>(args, "value") ?: "")
    promise.resolveAny(true)
}
"open_url" -> {
    try {
        val url = arg<String>(args, "url") ?: ""
        host.startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        promise.resolveAny(true)
    } catch (e: Exception) {
        promise.reject3("OPEN_URL", "Не удалось открыть ссылку", null)
    }
}
"update_state" -> promise.resolveAny(mapOf(
    "canInstall" to UpdateInstaller.canInstall(ctx),
    "silent" to UpdateInstaller.isSilentInstallAllowed(ctx),
))
"update_request_permission" -> {
    UpdateInstaller.openInstallPermission(ctx)
    promise.resolveAny(true)
}
"update_open_installer" -> {
    val sha = arg<String>(args, "sha256") ?: ""
    promise.resolveAny(true)
    try {
        UpdateInstaller.openCached(ctx, host.activity(), sha)
    } catch (e: Exception) {
        host.runOnUi {
            host.emit(mapOf("updateEvent" to "error", "message" to (e.message ?: "Не удалось открыть установщик")))
        }
    }
}
"update_cancel" -> {
    UpdateInstaller.cancelled = true
    promise.resolveAny(true)
}
"update_prefetch" -> {
    val url = arg<String>(args, "url") ?: ""
    val sha = arg<String>(args, "sha256") ?: ""
    promise.resolveAny(true)
    if (url.isNotBlank() && UpdateInstaller.isOnWifi(ctx)) Thread {
        try {
            UpdateInstaller.download(ctx, url, sha) { done, total ->
                host.runOnUi {
                    host.emit(mapOf("updateEvent" to "progress", "done" to done, "total" to total))
                }
            }
        } catch (e: Exception) { Log.w("AlphaVPN-Update", "prefetch failed", e) }
    }.start()
}
"update_last_result" -> promise.resolveAny(UpdateInstaller.takeResult(ctx))
"update_install" -> {
    val url = arg<String>(args, "url") ?: ""
    val sha = arg<String>(args, "sha256") ?: ""
    if (url.isBlank()) {
        promise.reject3("UPDATE_URL", "Нет ссылки на обновление", null)
    } else {
        promise.resolveAny(true)
        Thread {
            try {
                UpdateInstaller.installCachedOrDownloaded(ctx, host.activity(), url, sha) { done, total ->
                    host.runOnUi {
                        host.emit(mapOf("updateEvent" to "progress", "done" to done, "total" to total))
                    }
                }
            } catch (e: Exception) {
                host.runOnUi {
                    host.emit(
                        mapOf(
                            "updateEvent" to "error",
                            "message" to (e.message ?: "Не удалось скачать обновление"),
                        ),
                    )
                }
            }
        }.start()
    }
}
"split_apps" -> Thread {
    try {
        val value = SplitTunnel.apps(ctx)
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("SPLIT_APPS", e.message, null) } }
}.start()
"split_icon" -> Thread {
    val pkg = arg<String>(args, "package") ?: ""
    val uri = try { SplitTunnel.iconDataUri(ctx, pkg) } catch (e: Exception) { null }
    host.runOnUi { promise.resolveAny(uri) }
}.start()
"split_selected" -> promise.resolveAny(SplitTunnel.selected(ctx).toList())
"split_set" -> {
    val packages = (args["packages"] as? List<*>)?.map { it.toString() } ?: emptyList()
    promise.resolveAny(SplitTunnel.save(ctx, packages).toList())
}
"vpn_reconnect" -> Thread {
    try {
        val link = ctx.getSharedPreferences("alphavpn", Context.MODE_PRIVATE).getString("last_config", null)
            ?: throw IllegalStateException("Нет сохранённого сервера")
        NativeApi.disconnect(ctx)
        Thread.sleep(900)
        NativeApi.connect(ctx, link)
        host.runOnUi { promise.resolveAny(true) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("RECONNECT", e.message, null) } }
}.start()
"support_list" -> Thread {
    try {
        val value = NativeApi.supportTickets(ctx)
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("SUPPORT_LIST", e.message, null) } }
}.start()
"support_create" -> Thread {
    try {
        val value = NativeApi.supportCreate(
            ctx,
            arg<String>(args, "subject") ?: "",
            arg<String>(args, "message") ?: "",
            arg<String>(args, "email") ?: "",
        )
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("SUPPORT_CREATE", e.message, null) } }
}.start()
"support_ticket" -> Thread {
    try {
        val value = NativeApi.supportTicket(ctx, arg<String>(args, "id") ?: "")
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("SUPPORT_TICKET", e.message, null) } }
}.start()
"support_reply" -> Thread {
    try {
        val value = NativeApi.supportReply(
            ctx,
            arg<String>(args, "id") ?: "",
            arg<String>(args, "message") ?: "",
        )
        host.runOnUi { promise.resolveAny(value) }
    } catch (e: Exception) { host.runOnUi { promise.reject3("SUPPORT_REPLY", e.message, null) } }
}.start()
"ipv6_get" -> promise.resolveAny(NativeApi.ipv6Enabled(ctx))
"ipv6_set" -> {
    NativeApi.setIpv6(ctx, arg<Boolean>(args, "enabled") == true)
    promise.resolveAny(true)
}
"battery_status" -> promise.resolveAny(NativeApi.batteryOptimizationIgnored(ctx))
"request_battery_exemption" -> {
    if (NativeApi.batteryOptimizationIgnored(ctx)) {
        promise.resolveAny(true)
    } else {
        try {
            host.startActivity(Intent(
                android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                android.net.Uri.parse("package:$ctx.packageName")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            promise.resolveAny(true)
        } catch (e: Exception) {
            try {
                host.startActivity(Intent(android.provider.Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: Exception) { }
            promise.resolveAny(false)
        }
    }
}
"auto_connect_get" -> promise.resolveAny(NativeApi.autoConnectEnabled(ctx))
"auto_connect_set" -> {
    NativeApi.setAutoConnect(ctx, arg<Boolean>(args, "enabled") == true)
    promise.resolveAny(true)
}
"logout" -> { NativeApi.logout(ctx); promise.resolveAny(true) }
"disconnect" -> { AppEventLog.record(ctx, "VPN", "Запрошено отключение"); NativeApi.disconnect(ctx); promise.resolveAny(true) }
"connect" -> {
    try {
        val link = arg<String>(args, "link") ?: throw IllegalArgumentException("Сервер не выбран")
        AppEventLog.record(ctx, "VPN", "Запрошено подключение")
        val config = XrayConfig.build(link, ctx.filesDir.absolutePath)
        NativeApi.saveLastLink(ctx, link)
        val permission = VpnService.prepare(ctx)
        if (permission != null) {
            pendingConfig = config
            host.startActivityForResult(permission, REQUEST_VPN)
            promise.resolveAny("permission_required")
        } else {
            TunnelNotice.clear(ctx)
            NativeApi.connect(ctx, config)
            promise.resolveAny("started")
        }
    } catch (e: Exception) { AppEventLog.record(ctx, "ОШИБКА", "Ошибка запроса VPN: ${e.javaClass.simpleName}"); promise.reject3("VPN", e.message, null) }
}
"ping_server" -> Thread {
    try {
        val link = arg<String>(args, "link") ?: throw IllegalArgumentException("Сервер не выбран")
        // Reuse the production VLESS parser so the probe targets the exact
        // host and port that Xray will connect to.
        val config = org.json.JSONObject(XrayConfig.build(link, ctx.filesDir.absolutePath))
        val endpoint = config.getJSONArray("outbounds").getJSONObject(0)
            .getJSONObject("settings").getJSONArray("vnext").getJSONObject(0)
        val address = endpoint.getString("address")
        val port = endpoint.getInt("port")
        val startedAt = System.nanoTime()
        java.net.Socket().use { socket ->
            socket.connect(java.net.InetSocketAddress(address, port), 3500)
        }
        val elapsedMs = ((System.nanoTime() - startedAt) / 1_000_000L).coerceAtLeast(1L).toInt()
        host.runOnUi { promise.resolveAny(elapsedMs) }
    } catch (e: Exception) {
        host.runOnUi { promise.reject3("PING_SERVER", "Не удалось связаться с выбранным сервером: ${e.message ?: "тайм-аут"}", null) }
    }
}.start()
"probe_server" -> Thread {
    try {
        val link = arg<String>(args, "link") ?: throw IllegalArgumentException("Сервер не выбран")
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
            host.runOnUi { promise.resolveAny(mapOf("ok" to true, "ms" to ms, "mode" to "tunnel")) }
        } else {
            XrayCore.start(ctx.applicationContext, XrayConfig.build(link, ctx.filesDir.absolutePath))
            try {
                var ms = -1
                var lastError: Exception? = null
                for (attempt in 1..3) {
                    try { ms = probeThroughSocks(XrayConfig.SOCKS_PORT, 6000); break }
                    catch (e: Exception) { lastError = e; Thread.sleep(300) }
                }
                if (ms < 0) throw lastError ?: IllegalStateException("Сервер не отвечает")
                host.runOnUi { promise.resolveAny(mapOf("ok" to true, "ms" to ms, "mode" to "probe")) }
            } finally {
                // The user may have pressed Connect mid-probe; in
                // that case the service owns the core now.
                if (!AlphaVpnService.running && !AlphaVpnService.starting) XrayCore.stop()
            }
        }
    } catch (e: Exception) {
        host.runOnUi { promise.reject3("PROBE_SERVER", e.message ?: "Сервер не отвечает", null) }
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
            host.runOnUi { promise.resolveAny(mapOf("ok" to false, "error" to "not_connected")) }
            return@Thread
        }
        val timeoutMs = arg<Number>(args, "timeout_ms")?.toInt() ?: 6000
        val targets = ((args["targets"] as? List<*>) ?: emptyList<Any>())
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
        host.runOnUi { promise.resolveAny(mapOf("ok" to true, "mode" to "tunnel", "results" to results)) }
    } catch (e: Exception) {
        host.runOnUi { promise.reject3("PROVE_SITES", e.message ?: "Проверка не удалась", null) }
    }
}.start()
            // Настройки, которые интерфейс хранит сам: отложенное обновление и прочее.
            // Значения строками — JS приводит их к числу сам.
            "prefs_get" -> {
                val key = arg<String>(args, "key") ?: ""
                promise.resolveAny(if (key.isBlank()) null else NativeApi.prefsGet(ctx, key))
            }
            "prefs_set" -> {
                val key = arg<String>(args, "key") ?: ""
                val value = args["value"]
                if (key.isBlank()) {
                    promise.resolveAny(false)
                } else {
                    NativeApi.prefsSet(ctx, key, if (value == null) null else value.toString())
                    promise.resolveAny(true)
                }
            }
            "handle_deep_link" -> promise.resolveAny(handleDeepLink(arg<String>(args, "url")))
            // Ссылка, пришедшая до загрузки JS: забираем её при старте приложения.
            "take_deep_link" -> {
                val raw = pendingLink
                pendingLink = null
                promise.resolveAny(if (raw != null) handleDeepLink(raw) else false)
            }
            else -> promise.reject("E_NOT_IMPLEMENTED", "Метод не реализован")
        }
    }

    /**
     * Deep link из письма и личного кабинета: alphavpn://add, alphavpn://ref,
     * alphavpn://email-verified. Вызывается из JS при старте и при возврате в приложение.
     */
    fun handleDeepLink(raw: String?): Boolean {
        val uri = raw?.let { android.net.Uri.parse(it) } ?: return false
        if (uri.scheme != "alphavpn") return false
        return when (uri.host) {
            "add" -> importSubscription(uri)
            "ref" -> {
                val applied = captureInviteCode(uri)
                if (applied) host.emit(mapOf("inviteCode" to true))
                applied
            }
            "email-verified" -> {
                ctx.getSharedPreferences("alphavpn", Context.MODE_PRIVATE).edit()
                    .putBoolean("email_verified_pending", true).apply()
                emailVerifiedFromLink = true
                host.emit(mapOf("emailVerified" to true))
                true
            }
            else -> false
        }
    }

    private fun captureInviteCode(uri: android.net.Uri): Boolean {
        val code = uri.getQueryParameter("code")?.trim().orEmpty()
        if (!code.matches(Regex("[A-Za-z0-9]{4,16}"))) return false
        ctx.getSharedPreferences("alphavpn", Context.MODE_PRIVATE).edit()
            .putString("pending_ref_code", code.lowercase()).apply()
        return true
    }

    private fun importSubscription(uri: android.net.Uri): Boolean {
        val url = uri.getQueryParameter("url")?.trim().orEmpty()
        val code = uri.getQueryParameter("code")?.trim().orEmpty()
        val hasUrl = url.startsWith("https://") || url.startsWith("http://")
        if (!hasUrl && code.isEmpty()) return false
        if (hasUrl) {
            ctx.getSharedPreferences("alphavpn", Context.MODE_PRIVATE).edit()
                .putString("imported_sub_url", url).apply()
            AppEventLog.record(ctx, "ПОДПИСКА", "Подписка добавлена из личного кабинета")
            host.emit(mapOf("importedSubscription" to url))
        }
        if (code.isNotEmpty()) linkAccount(code)
        return true
    }

    private fun linkAccount(code: String) {
        Thread {
            try {
                NativeApi.loginWithCode(ctx, code)
                AppEventLog.record(ctx, "ВХОД", "Вход в аккаунт по кнопке из личного кабинета")
                host.runOnUi { host.emit(mapOf("accountLinked" to true)) }
            } catch (e: Exception) {
                host.runOnUi { host.emit(mapOf("importError" to (e.message ?: "Не удалось войти в аккаунт"))) }
            }
        }.start()
    }

    /** Результат системного диалога разрешения VPN — как в Flutter-версии. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_VPN) return
        if (resultCode == Activity.RESULT_OK) {
            pendingConfig?.let {
                NativeApi.connect(ctx, it)
                host.emit(mapOf("connected" to false, "connecting" to true))
            }
        } else {
            AppEventLog.record(ctx, "ОШИБКА", "Пользователь не предоставил разрешение Android на VPN")
            host.emit(mapOf("connected" to false, "error" to "Разрешение на VPN не предоставлено"))
        }
        pendingConfig = null
    }

    /** Проверка «насквозь»: HTTP-запрос через локальный SOCKS-порт Xray. */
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
        /** Ссылка из письма или кабинета, ожидающая загрузки React Native. */
        @Volatile var pendingLink: String? = null
        const val REQUEST_VPN = 7412
        const val REQUEST_POST_NOTIFICATIONS = 7413
    }
}

private inline fun <reified T> arg(map: Map<String, Any?>, key: String): T? = map[key] as? T

/** Flutter-овский error(code, message, details); React Native принимает два аргумента. */
private fun Promise.reject3(code: String, message: String?, details: Any?) {
    reject(code, message)
}
