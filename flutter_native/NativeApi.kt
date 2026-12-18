package com.alphavpn.app

import android.content.Context
import java.net.InetAddress
import android.os.Build
import android.provider.Settings
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object NativeApi {
    private const val GUEST_TICKETS = "guest_tickets"

    private fun prefs(context: Context) = context.getSharedPreferences("alphavpn", Context.MODE_PRIVATE)

    fun bootstrap(context: Context): Map<String, Any?> {
        val p = prefs(context)
        if (!TokenStore.has(context) && BuildConfig.GUEST_TRIAL_ENABLED) {
            p.edit().putBoolean("guest_mode", true).apply()
        }
        return mapOf("connected" to AlphaVpnService.running)
    }

    fun login(context: Context, email: String, password: String) {
        val address = email.trim()
        require(address.isNotBlank() && password.isNotBlank()) { "Введите email и пароль" }
        // The API rejects unverified accounts; persist a session only after a successful login.
        val token = Api.login(address, password)
        TokenStore.put(context, token)
        prefs(context).edit()
            .putString("email", address)
            .putBoolean("guest_mode", false)
            .apply()
    }

    fun loginWithCode(context: Context, code: String) {
        // The cabinet button carries a single-use code: it signs the app in, so the imported
        // subscription is no longer needed and the app switches to normal account mode.
        val (token, email) = Api.loginWithCode(code)
        TokenStore.put(context, token)
        prefs(context).edit()
            .putString("email", email)
            .putBoolean("guest_mode", false)
            .remove("imported_sub_url")
            .apply()
    }

    fun quests(context: Context): Map<String, Any?> =
        jsonMap(Api.quests(TokenStore.get(context), questHeaders(context)))

    fun claimQuest(context: Context, questId: String): Map<String, Any?> =
        jsonMap(Api.claimQuest(TokenStore.get(context), questHeaders(context), questId))

    fun applyReferral(context: Context, code: String): Map<String, Any?> =
        jsonMap(Api.applyReferral(TokenStore.get(context), questHeaders(context), code))

    fun supportTickets(context: Context): Map<String, Any?> {
        val token = TokenStore.get(context)
        if (token == null) return mapOf("guest" to true, "tickets" to guestTickets(context))
        val response = jsonMap(Api.supportList(token, questHeaders(context)))
        return mapOf("guest" to false, "tickets" to (response["tickets"] ?: emptyList<Any?>()))
    }

    fun supportCreate(context: Context, subject: String, message: String, email: String): Map<String, Any?> {
        val cleanSubject = subject.trim().take(200)
        val cleanMessage = message.trim().take(4000)
        require(cleanSubject.isNotBlank()) { "Укажите тему обращения" }
        require(cleanMessage.isNotBlank()) { "Опишите проблему" }
        val token = TokenStore.get(context)
        val address = email.trim().ifBlank { prefs(context).getString("email", "") ?: "" }
        if (token == null) require(address.isNotBlank()) { "Укажите email для ответа" }
        val response = Api.supportCreate(token, questHeaders(context), cleanSubject, cleanMessage, address)
        val id = response.optString("id")
        val guestToken = response.optString("token")
        if (id.isNotBlank() && guestToken.isNotBlank()) rememberGuestTicket(context, id, guestToken, cleanSubject)
        return jsonMap(response)
    }

    fun supportTicket(context: Context, ticketId: String): Map<String, Any?> =
        jsonMap(Api.supportTicket(TokenStore.get(context), questHeaders(context), ticketId, guestToken(context, ticketId)))

    fun supportReply(context: Context, ticketId: String, message: String): Map<String, Any?> {
        val clean = message.trim().take(4000)
        require(clean.isNotBlank()) { "Введите сообщение" }
        return jsonMap(Api.supportReply(TokenStore.get(context), questHeaders(context), ticketId, clean, guestToken(context, ticketId)))
    }

    /** Guest tickets live only on the device: the backend hands out a per-ticket token instead of an account. */
    private fun guestTickets(context: Context): List<Map<String, Any?>> {
        val raw = prefs(context).getString(GUEST_TICKETS, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { jsonMap(arr.getJSONObject(it)) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun guestToken(context: Context, ticketId: String): String? =
        guestTickets(context).firstOrNull { it["id"] == ticketId }?.get("token")?.toString()

    private fun rememberGuestTicket(context: Context, id: String, token: String, subject: String) {
        val kept = guestTickets(context).filter { it["id"] != id }
        val entry = mapOf<String, Any?>("id" to id, "token" to token, "subject" to subject, "status" to "open")
        val arr = JSONArray()
        (listOf(entry) + kept).take(50).forEach { arr.put(JSONObject(it)) }
        prefs(context).edit().putString(GUEST_TICKETS, arr.toString()).apply()
    }

    /** Guests are identified by their trial pair, which the backend hashes into guest_trials. */
    private fun questHeaders(context: Context): Map<String, String> {
        val identity = GuestIdentity.getOrCreate(context)
        return deviceHeaders(context) + mapOf("x-install-id" to identity.installId, "x-access-key" to identity.accessKey)
    }

    private fun jsonValue(value: Any?): Any? = when (value) {
        null, JSONObject.NULL -> null
        is JSONObject -> jsonMap(value)
        is JSONArray -> (0 until value.length()).map { jsonValue(value.opt(it)) }
        else -> value
    }

    private fun jsonMap(obj: JSONObject): Map<String, Any?> =
        obj.keys().asSequence().associateWith { jsonValue(obj.opt(it)) }

    fun onboardingSeen(context: Context): Boolean = prefs(context).getBoolean("onboarding_seen_v1", false)

    fun trialIdentifier(context: Context): String = GuestIdentity.getOrCreate(context).installId

    fun setOnboardingSeen(context: Context) { prefs(context).edit().putBoolean("onboarding_seen_v1", true).apply() }

    fun accountIdentity(context: Context): Map<String, Any?> {
        val p = prefs(context)
        val token = TokenStore.get(context)
        return mapOf("authenticated" to (token != null), "email" to if (token != null) (p.getString("email", "") ?: "") else "")
    }

    fun register(context: Context, email: String, password: String) {
        require(email.isNotBlank() && password.length in 10..128) { "Проверьте email и пароль (10–128 символов)" }
        // Registration only creates the account and triggers the verification email.
        // Do not call login or persist a session until the user verifies their email.
        Api.register(email.trim(), password)
    }

    fun createOrder(context: Context, planId: String, promo: String = ""): Map<String, Any?> {
        val token = TokenStore.get(context) ?: throw ApiException("Войдите в аккаунт для покупки подписки")
        return try {
            orderMap(Api.createOrder(token, planId, promo))
        } catch (e: ApiException) {
            if (e.message == "SESSION") {
                logout(context)
                throw ApiException("Сессия завершена. Войдите снова.")
            }
            throw e
        }
    }

    fun plans(): List<Map<String, Any?>> {
        val plans = Api.plans()
        return (0 until plans.length()).map { index ->
            val plan = plans.getJSONObject(index)
            mapOf(
                "id" to plan.optString("id"),
                "name" to plan.optString("name"),
                "days" to plan.optInt("days"),
                "price" to plan.optInt("price"),
                "description" to plan.optString("description"),
                "popular" to plan.optBoolean("popular"),
            )
        }
    }

    fun promoCheck(code: String): Map<String, Any?> {
        val body = Api.promoCheck(code.trim().uppercase())
        return mapOf(
            "valid" to body.optBoolean("valid"),
            "percent" to body.optInt("percent"),
            "reason" to body.optString("reason"),
        )
    }

    fun payOrder(context: Context, orderId: String): Map<String, Any?> {
        val token = TokenStore.get(context) ?: throw ApiException("Сессия завершена. Войдите снова.")
        return try {
            val body = Api.payOrder(token, orderId)
            mapOf("order_id" to body.optString("order_id"), "payment_url" to body.optString("payment_url"),
                "reused" to body.optBoolean("reused"))
        } catch (e: ApiException) {
            if (e.message == "SESSION") {
                logout(context)
                throw ApiException("Сессия завершена. Войдите снова.")
            }
            throw e
        }
    }

    fun devices(context: Context): Map<String, Any?> {
        val token = TokenStore.get(context) ?: throw ApiException("Войдите в аккаунт, чтобы увидеть устройства")
        return try {
            val body = Api.devices(token)
            val list = body.optJSONArray("devices") ?: org.json.JSONArray()
            mapOf(
                "total" to body.optInt("total"),
                "limit" to body.optInt("limit"),
                "remaining" to body.optInt("remaining"),
                "devices" to (0 until list.length()).map { index ->
                    val d = list.getJSONObject(index)
                    mapOf(
                        "hwid" to d.optString("hwid"),
                        "platform" to d.optString("platform"),
                        "os_version" to d.optString("osVersion"),
                        "model" to d.optString("deviceModel"),
                        "updated_at" to d.optString("updatedAt"),
                    )
                },
            )
        } catch (e: ApiException) {
            if (e.message == "SESSION") {
                logout(context)
                throw ApiException("Сессия завершена. Войдите снова.")
            }
            throw e
        }
    }

    fun deleteDevice(context: Context, hwid: String) {
        val token = TokenStore.get(context) ?: throw ApiException("Сессия завершена. Войдите снова.")
        try {
            Api.deleteDevice(token, hwid)
        } catch (e: ApiException) {
            if (e.message == "SESSION") {
                logout(context)
                throw ApiException("Сессия завершена. Войдите снова.")
            }
            throw e
        }
    }

    fun forgotPassword(email: String) {
        require(email.trim().contains("@")) { "Введите email аккаунта" }
        Api.forgotPassword(email)
    }

    fun checkOrder(context: Context, orderId: String): Map<String, Any?> {
        val token = TokenStore.get(context) ?: throw ApiException("Сессия завершена. Войдите снова.")
        return try {
            orderMap(Api.getOrder(token, orderId))
        } catch (e: ApiException) {
            if (e.message == "SESSION") {
                logout(context)
                throw ApiException("Сессия завершена. Войдите снова.")
            }
            throw e
        }
    }

    /** Opens the web cabinet in the browser already signed in to the same account. */
    fun openWebCabinet(context: Context): Boolean {
        val token = TokenStore.get(context) ?: throw ApiException("Войдите в аккаунт")
        val url = Api.webCode(token).optString("url")
        val uri = android.net.Uri.parse(url)
        if (uri.scheme != "https" || uri.host != "alphavpnshop.ru") throw ApiException("Сервер вернул недопустимую ссылку")
        val intent = android.content.Intent(android.content.Intent.ACTION_VIEW, uri)
            .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
        return true
    }

    fun accountOrders(context: Context): List<Map<String, Any?>> {
        val token = TokenStore.get(context) ?: throw ApiException("Войдите в аккаунт, чтобы увидеть заказы")
        return try {
            val orders = Api.accountOrders(token)
            (0 until orders.length()).map { index -> orderMap(orders.getJSONObject(index)) }
        } catch (e: ApiException) {
            if (e.message == "SESSION") {
                logout(context)
                throw ApiException("Сессия завершена. Войдите снова.")
            }
            throw e
        }
    }

    private fun orderMap(order: JSONObject): Map<String, Any?> {
        fun value(key: String): String? = if (order.isNull(key)) null else order.optString(key).takeIf { it.isNotBlank() }
        return mapOf(
            "id" to (value("id") ?: value("order_id")),
            "order_id" to value("order_id"),
            "plan_id" to value("plan_id"),
            "plan_name" to value("plan_name"),
            "amount" to value("amount"),
            "status" to (value("status") ?: value("payment_status")),
            "payment_status" to value("payment_status"),
            "provisioning_status" to value("provisioning_status"),
            "payment_url" to value("payment_url"),
            "subscription_url" to value("subscription_url"),
            "created_at" to value("created_at"),
            "paid_at" to value("paid_at"),
            "expires_at" to value("expires_at"),
            "qr_code" to value("qr_code")
        )
    }

    fun guest(context: Context) {
        // Reuse a previously issued guest URL. A temporary subscription-server
        // outage must not create another guest-trial request on every tap.
        val cached = GuestIdentity.getSubscriptionUrl(context)
        if (cached == null) {
            val identity = GuestIdentity.getOrCreate(context)
            val trial = Api.guestTrial(identity.installId, identity.accessKey)
            GuestIdentity.saveSubscriptionUrl(context, trial.subscriptionUrl)
        }
        TokenStore.clear(context)
        prefs(context).edit().putBoolean("guest_mode", true).apply()
    }

    private fun fetchGuestSubscription(url: String, headers: Map<String, String>): SubInfo {
        return try {
            Api.fetchSubscription(url, headers)
        } catch (e: ApiException) {
            val message = e.message.orEmpty().lowercase(Locale.ROOT)
            if (message.contains("подписка истекла") ||
                message.contains("срок действия истёк") ||
                message.contains("срок действия истек") ||
                message.contains("expired")) {
                throw ApiException("Пробный период завершён. Войдите в аккаунт и купите подписку, чтобы продолжить пользоваться AlphaVPN.")
            }
            if (listOf(502, 503, 504).any { e.message?.contains("вернул " + it) == true }) {
                throw ApiException("Гостевой доступ уже сохранён, но сервер подписок временно недоступен. Подождите немного и нажмите «Повторить». Новая гостевая заявка не создаётся.")
            }
            throw e
        }
    }

    fun refresh(context: Context): Map<String, Any?> {
        val p = prefs(context)
        val token = TokenStore.get(context)
        val imported = p.getString("imported_sub_url", null)
        val guest = token == null && imported == null && p.getBoolean("guest_mode", false)
        if (token == null && !guest && imported == null) throw ApiException("Войдите в аккаунт или активируйте бесплатный доступ")
        val headers = deviceHeaders(context)
        val accountEmail = if (token == null) p.getString("email", "") ?: "" else try {
            Api.currentUserEmail(token).also { p.edit().putString("email", it).apply() }
        } catch (e: ApiException) {
            if (e.message == "SESSION") {
                logout(context)
                throw ApiException("Сессия завершена. Войдите снова.")
            }
            p.getString("email", "") ?: ""
        }
        val info = if (imported != null) {
            try {
                Api.fetchSubscription(imported, headers)
            } catch (e: ApiException) {
                p.edit().remove("imported_sub_url").apply()
                throw ApiException("Ссылка подписки недействительна. Скопируйте новую в личном кабинете.")
            }
        } else if (guest) {
            val cached = GuestIdentity.getSubscriptionUrl(context)
            if (cached == null) {
                val identity = GuestIdentity.getOrCreate(context)
                val trial = Api.guestTrial(identity.installId, identity.accessKey)
                GuestIdentity.saveSubscriptionUrl(context, trial.subscriptionUrl)
                fetchGuestSubscription(trial.subscriptionUrl, headers)
            } else {
                try { fetchGuestSubscription(cached, headers) }
                catch (e: ApiException) {
                    val rejected = listOf(403, 404, 410).any { e.message?.startsWith("Сервер подписки вернул " + it) == true }
                    if (!rejected) throw e
                    // A rejected guest URL means this trial is no longer valid.
                    // Never silently issue another trial; show the expired-trial screen.
                    throw ApiException("Пробный период завершён. Войдите в аккаунт и купите подписку, чтобы продолжить пользоваться AlphaVPN.")
                }
            }
        } else {
            try { Api.fetchSubscription(Api.subscriptionUrl(token!!), headers) }
            catch (e: ApiException) {
                if (e.message == "SESSION") { logout(context); throw ApiException("Сессия завершена. Войдите снова.") }
                throw e
            }
        }
        val gb = 1024.0 * 1024 * 1024
        var used = String.format(Locale.US, "%.1f ГБ", info.usedBytes / gb)
        var total = if (info.totalBytes > 0) String.format(Locale.US, "%.0f ГБ", info.totalBytes / gb) else "Безлимит"
        var expiry = if (info.expireEpoch > 0) SimpleDateFormat("dd.MM.yyyy", Locale.getDefault()).format(Date(info.expireEpoch * 1000)) else "—"
        var daysText = ""
        var trafficLine = ""
        var devicesText = ""
        var percent = if (info.totalBytes > 0) (info.usedBytes.toDouble() / info.totalBytes * 100).toInt().toString() + "%" else "∞"

        // The server formats the numbers so the app, the site and the mini-app agree.
        if (token != null) {
            try {
                val sub = Api.me(token).optJSONObject("subscription") ?: JSONObject()
                val traffic = sub.optJSONObject("traffic") ?: JSONObject()
                val devices = sub.optJSONObject("devices") ?: JSONObject()
                if (traffic.optString("used_text").isNotEmpty()) used = traffic.optString("used_text")
                if (traffic.optString("limit_text").isNotEmpty()) total = traffic.optString("limit_text")
                if (sub.optString("expires_text").isNotEmpty()) expiry = sub.optString("expires_text")
                trafficLine = traffic.optString("line")
                daysText = sub.optString("days_left_text")
                devicesText = devices.optString("text")
                percent = if (traffic.isNull("percent")) "∞" else traffic.optDouble("percent").toString()
            } catch (_: Exception) {
                // Keep the locally derived strings when /api/me is unavailable.
            }
        }
        val remaining = remaining(info.expireEpoch)

        return mapOf(
            "servers" to info.servers.map { mapOf("name" to it.name, "link" to it.link) },
            "access" to if (guest) "Пробный доступ • 1 устройство • " + remaining else "Подписка активна • до " + expiry,
            "expireEpoch" to info.expireEpoch,
            "traffic" to used + " из " + total,
            "used" to used,
            "limit" to total,
            "trafficLine" to trafficLine,
            "daysText" to daysText,
            "devicesText" to devicesText,
            "usage" to percent,
            "expiry" to expiry,
            "guest" to guest,
            "email" to accountEmail,
            "connected" to AlphaVpnService.running
        )
    }

    /** Byte counters for the current tunnel session, refreshed once a second by the service. */
    fun sessionTraffic(): Map<String, Any?> = mapOf(
        "rx" to AlphaVpnService.liveSessionRx,
        "tx" to AlphaVpnService.liveSessionTx,
        "rxRate" to AlphaVpnService.liveRxRate,
        "txRate" to AlphaVpnService.liveTxRate,
        "since" to AlphaVpnService.connectedSince,
        "running" to AlphaVpnService.running
    )

    /**
     * Exit address of the current connection. The plain /api/myip call leaves the phone outside
     * the tunnel (the app excludes itself from the VPN), so it reports the operator or LAN
     * address; the tunnel-routed call and the node address are tried first.
     */
    fun exitIp(context: Context): String {
        val notes = mutableListOf<String>()
        if (AlphaVpnService.running) {
            try {
                val ip = Api.myIpThroughTunnel(XrayConfig.SOCKS_PORT)
                if (isPublicAddress(ip)) {
                    AppEventLog.record(context, "СЕТЬ", "Внешний IP узла: $ip")
                    return ip
                }
                notes += "туннель вернул $ip"
            } catch (e: Exception) {
                notes += "туннель: ${e.message ?: e.javaClass.simpleName}"
            }
            val node = AlphaVpnService.serverAddress
            if (node.isNotBlank()) {
                try {
                    val ip = InetAddress.getByName(node).hostAddress ?: ""
                    if (isPublicAddress(ip)) {
                        AppEventLog.record(context, "СЕТЬ", "IP узла $node: $ip")
                        return ip
                    }
                } catch (e: Exception) {
                    notes += "узел $node: ${e.message ?: e.javaClass.simpleName}"
                }
            }
        }
        try {
            val ip = Api.myIp()
            if (isPublicAddress(ip)) return ip
            notes += "myip вернул $ip"
        } catch (e: Exception) {
            notes += "myip: ${e.message ?: e.javaClass.simpleName}"
        }
        AppEventLog.record(context, "СЕТЬ", "Не удалось узнать внешний IP: " + notes.joinToString("; "))
        return ""
    }

    /** Loopback, LAN, CGNAT and other reserved ranges are not an exit address worth showing. */
    private fun isPublicAddress(raw: String): Boolean {
        val ip = raw.trim().removeSurrounding("[", "]").substringBefore('%')
        if (ip.isEmpty()) return false
        if (ip.contains(':')) {
            val lower = ip.lowercase()
            return !(lower == "::1" || lower.startsWith("fc") || lower.startsWith("fd") || lower.startsWith("fe80"))
        }
        val parts = ip.split('.').mapNotNull { it.toIntOrNull() }
        if (parts.size != 4) return false
        val a = parts[0]
        val b = parts[1]
        return when {
            a == 0 || a == 10 || a == 127 || a >= 224 -> false
            a == 172 && b in 16..31 -> false
            a == 192 && b == 168 -> false
            a == 169 && b == 254 -> false
            a == 100 && b in 64..127 -> false
            a == 198 && b in 18..19 -> false
            else -> true
        }
    }

    fun getFavorites(context: Context): List<String> =
        prefs(context).getStringSet("favorite_servers", emptySet())?.toList() ?: emptyList()

    fun saveFavorites(context: Context, values: List<String>) {
        prefs(context).edit().putStringSet("favorite_servers", values.toSet()).apply()
    }

    fun logout(context: Context) {
        disconnect(context)
        TokenStore.clear(context)
        prefs(context).edit().remove("email").remove("imported_sub_url")
            .putBoolean("guest_mode", BuildConfig.GUEST_TRIAL_ENABLED).apply()
    }

    fun connect(context: Context, config: String) {
        // Remember the last working config so the boot receiver can restore the tunnel.
        prefs(context).edit().putString("last_config", config).apply()
        val intent = android.content.Intent(context, AlphaVpnService::class.java)
            .setAction(AlphaVpnService.ACTION_START)
            .putExtra(AlphaVpnService.EXTRA_CONFIG, config)
        context.startService(intent)
    }

    fun dnsServers(context: Context): String = prefs(context).getString("dns_servers", "") ?: ""

    fun setDnsServers(context: Context, value: String) {
        prefs(context).edit().putString("dns_servers", value.take(120)).apply()
    }

    fun appVersion(context: Context): Map<String, Any> {
        return try {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode.toInt() else @Suppress("DEPRECATION") info.versionCode
            mapOf(
                "code" to code,
                "name" to (info.versionName ?: ""),
                "package" to context.packageName,
                "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: ""),
            )
        } catch (_: Exception) {
            mapOf("code" to 0, "name" to "", "package" to context.packageName, "abi" to "")
        }
    }

    fun ipv6Enabled(context: Context): Boolean = prefs(context).getBoolean("ipv6_enabled", false)

    fun setIpv6(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean("ipv6_enabled", enabled).apply()
    }

    /** False when Android may still freeze the tunnel in the background. */
    fun batteryOptimizationIgnored(context: Context): Boolean {
        val manager = context.getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager ?: return true
        return manager.isIgnoringBatteryOptimizations(context.packageName)
    }

    fun autoConnectEnabled(context: Context): Boolean = prefs(context).getBoolean("auto_connect", false)

    fun setAutoConnect(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean("auto_connect", enabled).apply()
    }

    fun lastConfig(context: Context): String? = prefs(context).getString("last_config", null)

    fun disconnect(context: Context) {
        context.startService(android.content.Intent(context, AlphaVpnService::class.java).setAction(AlphaVpnService.ACTION_STOP))
    }

    private fun deviceHeaders(context: Context): Map<String, String> {
        val id = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
        val hwid = MessageDigest.getInstance("SHA-256").digest(("alphavpn:" + id).toByteArray())
            .joinToString("") { "%02x".format(it) }.take(32)
        return mapOf(
            "x-hwid" to hwid, "x-device-os" to "Android",
            "x-ver-os" to Build.VERSION.RELEASE,
            "x-device-model" to Build.MODEL.filter { it.code in 32..126 }.ifEmpty { "Android" }
        )
    }

    private fun remaining(expireEpoch: Long): String {
        if (expireEpoch <= 0L) return "срок не указан"
        val seconds = expireEpoch - System.currentTimeMillis() / 1000L
        if (seconds <= 0L) return "период завершён"
        val days = seconds / 86400L
        val hours = seconds % 86400L / 3600L
        return when { days > 0 -> "осталось " + days + " дн. " + hours + " ч."; hours > 0 -> "осталось " + hours + " ч."; else -> "осталось менее часа" }
    }
}
