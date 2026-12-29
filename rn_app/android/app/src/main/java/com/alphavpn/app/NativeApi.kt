package com.alphavpn.app

import android.content.Context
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

    /** Значение из настроек приложения; null — ключа нет. */
    fun prefsGet(context: Context, key: String): String? =
        prefs(context).all[key]?.toString()

    /** Запись настройки; null удаляет ключ. */
    fun prefsSet(context: Context, key: String, value: String?) {
        val editor = prefs(context).edit()
        if (value == null) editor.remove(key) else editor.putString(key, value)
        editor.apply()
    }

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

    fun applyReferral(context: Context, code: String): Map<String, Any?> =
        jsonMap(Api.applyReferral(TokenStore.get(context), apiHeaders(context), code))

    /** Сообщения рассылки из админки: сервер отдаёт только непоказанные этому пользователю. */
    fun pushPending(context: Context): List<Map<String, Any?>> {
        val arr = Api.pushPending(TokenStore.get(context), apiHeaders(context))
        return (0 until arr.length()).mapNotNull { arr.optJSONObject(it)?.let(::jsonMap) }
    }

    fun pushSeen(context: Context, ids: List<Int>) {
        if (ids.isEmpty()) return
        Api.pushSeen(TokenStore.get(context), apiHeaders(context), ids)
    }

    fun supportTickets(context: Context): Map<String, Any?> {
        val token = TokenStore.get(context)
        if (token == null) return mapOf("guest" to true, "tickets" to guestTickets(context))
        val response = jsonMap(Api.supportList(token, apiHeaders(context)))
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
        val response = Api.supportCreate(token, apiHeaders(context), cleanSubject, cleanMessage, address)
        val id = response.optString("id")
        val guestToken = response.optString("token")
        if (id.isNotBlank() && guestToken.isNotBlank()) rememberGuestTicket(context, id, guestToken, cleanSubject)
        return jsonMap(response)
    }

    fun supportTicket(context: Context, ticketId: String): Map<String, Any?> =
        jsonMap(Api.supportTicket(TokenStore.get(context), apiHeaders(context), ticketId, guestToken(context, ticketId)))

    fun supportReply(context: Context, ticketId: String, message: String): Map<String, Any?> {
        val clean = message.trim().take(4000)
        require(clean.isNotBlank()) { "Введите сообщение" }
        return jsonMap(Api.supportReply(TokenStore.get(context), apiHeaders(context), ticketId, clean, guestToken(context, ticketId)))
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
    private fun apiHeaders(context: Context): Map<String, String> {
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
            val trial = Api.guestTrial(context, identity.installId, identity.accessKey)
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
                val trial = Api.guestTrial(context, identity.installId, identity.accessKey)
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
        // «128.2 ГБ из Безлимит» читается как ошибка: у безлимита нет второй половины.
        val unlimited = total.none { it.isDigit() }

        return mapOf(
            "servers" to info.servers.map { mapOf("name" to it.name, "link" to it.link) },
            "access" to if (guest) "Пробный доступ • 1 устройство • " + remaining else "Подписка активна • до " + expiry,
            "expireEpoch" to info.expireEpoch,
            "traffic" to if (unlimited) used + " · без лимита" else used + " из " + total,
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

    /** Exit address of the current connection; empty when the request fails. */
    fun exitIp(): String = try { Api.myIp() } catch (_: Exception) { "" }

    /**
     * Скорость приёма через туннель. Свои сокеты приложение в VPN не отправляет,
     * поэтому качаем через локальный SOCKS ядра — иначе замер был бы про домашний канал.
     */
    private fun readFully(input: java.io.InputStream, buffer: ByteArray) {
        var offset = 0
        while (offset < buffer.size) {
            val read = input.read(buffer, offset, buffer.size - offset)
            if (read <= 0) throw java.io.EOFException("соединение закрыто")
            offset += read
        }
    }

    private fun tcpProbe(host: String, port: Int, timeout: Int): String {
        val started = System.currentTimeMillis()
        return try {
            java.net.Socket().use { socket ->
                socket.connect(java.net.InetSocketAddress(host, port), timeout)
                "ok ${System.currentTimeMillis() - started} мс"
            }
        } catch (e: Exception) {
            "ошибка ${e.javaClass.simpleName}"
        }
    }

    private fun tlsProbe(host: String, sni: String, port: Int, timeout: Int): String {
        val started = System.currentTimeMillis()
        return try {
            // Сертификат здесь не проверяем: задача — понять, доходит ли рукопожатие,
            // а у Reality сертификат чужого сайта.
            val permissive = arrayOf<javax.net.ssl.TrustManager>(object : javax.net.ssl.X509TrustManager {
                override fun checkClientTrusted(chain: Array<java.security.cert.X509Certificate>?, authType: String?) = Unit
                override fun checkServerTrusted(chain: Array<java.security.cert.X509Certificate>?, authType: String?) = Unit
                override fun getAcceptedIssuers(): Array<java.security.cert.X509Certificate> = emptyArray()
            })
            val context = javax.net.ssl.SSLContext.getInstance("TLS")
            context.init(null, permissive, null)
            val factory = context.socketFactory
            (factory.createSocket() as javax.net.ssl.SSLSocket).use { socket ->
                socket.connect(java.net.InetSocketAddress(host, port), timeout)
                socket.sslParameters = socket.sslParameters.apply {
                    serverNames = listOf(javax.net.ssl.SNIHostName(sni))
                }
                socket.startHandshake()
                "ok ${socket.session.protocol} ${System.currentTimeMillis() - started} мс"
            }
        } catch (e: Exception) {
            "ошибка ${e.javaClass.simpleName}: ${(e.message ?: "").take(40)}"
        }
    }

    /** Запрос через локальный SOCKS ядра: сначала CONNECT, при httpPath ещё и GET. */
    private fun socksProbeRequest(host: String, port: Int, httpPath: String?, timeout: Int): String {
        val started = System.currentTimeMillis()
        return try {
            java.net.Socket().use { socket ->
                socket.connect(java.net.InetSocketAddress("127.0.0.1", XrayConfig.SOCKS_PORT), timeout)
                socket.soTimeout = timeout
                val output = socket.getOutputStream()
                val input = socket.getInputStream()
                output.write(byteArrayOf(5, 1, 0))
                output.flush()
                val greeting = ByteArray(2)
                readFully(input, greeting)
                if (greeting[0] != 5.toByte() || greeting[1] != 0.toByte()) return "socks отказ"
                val address = if (host.matches(Regex("^[0-9.]+$"))) {
                    byteArrayOf(1) + java.net.InetAddress.getByName(host).address
                } else {
                    byteArrayOf(3, host.length.toByte()) + host.toByteArray()
                }
                output.write(byteArrayOf(5, 1, 0) + address + byteArrayOf((port shr 8).toByte(), port.toByte()))
                output.flush()
                val head = ByteArray(4)
                readFully(input, head)
                if (head[1] != 0.toByte()) return "socks код ${head[1].toInt() and 0xFF}"
                when (head[3].toInt()) {
                    1 -> readFully(input, ByteArray(4))
                    4 -> readFully(input, ByteArray(16))
                    3 -> { val length = input.read(); readFully(input, ByteArray(length)) }
                }
                readFully(input, ByteArray(2))
                if (httpPath == null) return "ok ${System.currentTimeMillis() - started} мс"
                output.write("GET $httpPath HTTP/1.1\r\nHost: $host\r\nConnection: close\r\n\r\n".toByteArray())
                output.flush()
                val line = ByteArray(96)
                val read = input.read(line)
                if (read <= 0) "connect ok, ответа нет" else "ok " + String(line, 0, read).lineSequence().first()
            }
        } catch (e: Exception) {
            "ошибка ${e.javaClass.simpleName}: ${(e.message ?: "").take(40)}"
        }
    }

    /** Самопроверка: где именно рвётся — сеть до узла, TLS, или данные в туннеле. */
    fun selfTest(context: Context): String {
        val link = lastLink(context).orEmpty()
        val uri = try { android.net.Uri.parse(link) } catch (_: Exception) { null }
        val host = uri?.host ?: ""
        val port = if ((uri?.port ?: -1) > 0) uri!!.port else 443
        val ip = try { java.net.InetAddress.getByName(host)?.hostAddress ?: host } catch (_: Throwable) { host }
        val results = mutableListOf<String>()
        AppEventLog.record(context, "ПРОВЕРКА", "старт, узел $host:$port")
        results += "узел $ip:$port"
        results += "сеть: " + tcpProbe(ip, port, 5_000)
        results += "tls: " + tlsProbe(ip, host, port, 6_000)
        // Тот же сайт по адресу: сравнение с проверкой по имени показывает,
        // теряется ли адрес назначения по дороге.
        results += "туннель/адрес example.com: " + socksProbeRequest("93.184.216.34", 80, "/", 8_000)
        results += "туннель/имя: " + socksProbeRequest("example.com", 80, "/", 8_000)
        results += "туннель/узел: " + socksProbeRequest(ip, port, null, 8_000)
        // Каждая проверка отдельной строкой: журнал режет длинные сообщения.
        results.forEach { AppEventLog.record(context, "ПРОВЕРКА", it) }
        return results.joinToString("; ")
    }

    fun speedTest(bytes: Int = 5_000_000): Map<String, Any> {
        if (!AlphaVpnService.running) throw ApiException("Сначала подключите VPN")
        val proxy = java.net.Proxy(
            java.net.Proxy.Type.SOCKS,
            java.net.InetSocketAddress("127.0.0.1", XrayConfig.SOCKS_PORT),
        )
        // Один адрес недостаточно: HTTPS через локальный SOCKS иногда не проходит,
        // а замер обязан ответить числом, а не таймаутом.
        val targets = listOf(
            "https://speed.cloudflare.com/__down?bytes=$bytes",
            "http://speed.cloudflare.com/__down?bytes=$bytes",
            "http://cachefly.cachefly.net/10mb.test",
        )
        val report = mutableListOf<String>()
        var bestBytes = 0L
        var bestMs = 0L
        var lastError = ""
        for (url in targets) {
            val host = url.substringAfter("://").substringBefore("/")
            val started = System.currentTimeMillis()
            try {
                val total = downloadOnce(url, proxy, 8_000, 6_000, 8_000)
                val elapsed = (System.currentTimeMillis() - started).coerceAtLeast(1L)
                report += "$host=${total / 1024} КБ"
                if (total > bestBytes) {
                    bestBytes = total
                    bestMs = elapsed
                }
                if (bestBytes >= 300_000) break
            } catch (e: Exception) {
                lastError = "${e.javaClass.simpleName}: ${e.message}"
                report += "$host=ошибка ($lastError)"
            }
        }
        val probe = report.joinToString("; ")
        if (bestBytes < 100_000) throw ApiException("Туннель не пропускает данные. $probe")
        val mbps = bestBytes * 8.0 / bestMs / 1000.0
        return mapOf(
            "mbps" to Math.round(mbps * 10) / 10.0,
            "bytes" to bestBytes,
            "ms" to bestMs,
            "probe" to probe,
        )
    }

    private fun downloadOnce(
        url: String,
        proxy: java.net.Proxy,
        windowMs: Long,
        connectTimeout: Int,
        readTimeout: Int,
    ): Long {
        val connection = java.net.URL(url).openConnection(proxy) as java.net.HttpURLConnection
        connection.connectTimeout = connectTimeout
        connection.readTimeout = readTimeout
        connection.instanceFollowRedirects = true
        connection.setRequestProperty("User-Agent", "AlphaVPN-Android/1.0")
        val started = System.currentTimeMillis()
        var total = 0L
        try {
            connection.inputStream.use { input ->
                val buffer = ByteArray(64 * 1024)
                while (System.currentTimeMillis() - started < windowMs) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    total += read
                }
            }
        } finally {
            connection.disconnect()
        }
        return total
    }

    /**
     * Отправляет журнал и состояние туннеля в поддержку. С телефона иначе не видно,
     * где именно рвётся: туннель поднят, но данные не идут.
     */
    fun reportDiagnostics(context: Context, verdict: String): Boolean {
        val serverName = try {
            android.net.Uri.decode(lastLink(context).orEmpty().substringAfter("#", ""))
        } catch (_: Exception) {
            ""
        }
        val wifi = try {
            (context.getSystemService(Context.CONNECTIVITY_SERVICE) as? android.net.ConnectivityManager)
                ?.activeNetworkInfo?.type == android.net.ConnectivityManager.TYPE_WIFI
        } catch (_: Exception) {
            false
        }
        val carrier = try {
            (context.getSystemService(Context.TELEPHONY_SERVICE) as? android.telephony.TelephonyManager)
                ?.networkOperatorName?.trim().orEmpty()
        } catch (_: Exception) {
            ""
        }
        val checks = JSONArray()
            .put(JSONObject().put("name", "server").put("value", serverName.take(40)))
            .put(JSONObject().put("name", "tunnel").put("value", if (AlphaVpnService.running) "up" else "down"))
            .put(JSONObject().put("name", "network").put("value", if (wifi) "wifi" else "mobile"))
            .put(JSONObject().put("name", "socks").put("value", socksProbe()))
        val body = JSONObject()
            .put("install_id", trialIdentifier(context))
            .put("email", prefs(context).getString("email", "") ?: "")
            .put("operator", carrier)
            .put("app_version", "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
            .put("device", "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} / Android ${android.os.Build.VERSION.RELEASE}" +
                " / ${android.os.Build.SUPPORTED_ABIS.firstOrNull() ?: "?"}" +
                " / ${if (android.os.Build.SUPPORTED_64_BIT_ABIS.isNotEmpty()) "64" else "32"} бита")
            .put("verdict", verdict.take(200))
            .put("checks", checks)
            .put("version", appVersion(context)["name"].toString() + " (" + appVersion(context)["code"] + ")")
            .put("config", prefs(context).getString("last_config", "").orEmpty()
                .replace(Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"), "uuid-hidden"))
            .put("log", AppEventLog.read(context).takeLast(4000) +
                "\n--- TUN-прослойка ---\n" + hevTail(context) +
                "\n--- ядро ---\n" + XrayCore.statusTail(1200) +
                "\n--- журнал ядра ---\n" + xrayTail(context) +
                "\n--- этапы запуска и падения ---\n" + bootStages(context))
        val connection = java.net.URL(BuildConfig.BASE_URL + "/api/diagnostics/report")
            .openConnection() as java.net.HttpURLConnection
        connection.requestMethod = "POST"
        connection.connectTimeout = 12_000
        connection.readTimeout = 12_000
        connection.doOutput = true
        connection.setRequestProperty("Content-Type", "application/json")
        connection.setRequestProperty("User-Agent", "AlphaVPN-Android/1.0")
        return try {
            connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            connection.responseCode in 200..299
        } finally {
            connection.disconnect()
        }
    }

    /** Хвост журнала TUN-прослойки: видно, теряется ли трафик уже внутри телефона. */
    private fun xrayTail(context: Context): String = try {
        java.io.File(context.filesDir, "xray.log").readText().takeLast(2500)
    } catch (_: Exception) {
        "журнала ядра нет"
    }

    private fun hevTail(context: Context): String = try {
        java.io.File(context.filesDir, "hev.log").readText().takeLast(1500)
    } catch (_: Exception) {
        ""
    }

    /** Метки фаз и стек последнего падения: без них причина вылета неизвестна. */
    private fun bootStages(context: Context): String = try {
        java.io.File(context.filesDir, "boot.txt").readText().takeLast(1500)
    } catch (_: Exception) {
        ""
    }

    /** Проверяет, отвечает ли локальный SOCKS ядра — половина отказов видна уже здесь. */
    private fun socksProbe(): String = try {
        java.net.Socket().use { socket ->
            socket.connect(java.net.InetSocketAddress("127.0.0.1", XrayConfig.SOCKS_PORT), 2_000)
            socket.soTimeout = 2_000
            socket.getOutputStream().write(byteArrayOf(5, 1, 0))
            val reply = ByteArray(2)
            if (socket.getInputStream().read(reply) == 2 && reply[1].toInt() == 0) "ok" else "handshake-fail"
        }
    } catch (e: Exception) {
        "closed: ${e.javaClass.simpleName}"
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
        // Отметка о запросе, а не starting: по starting сервис отбрасывает команду старта.
        AlphaVpnService.requestedAt = android.os.SystemClock.elapsedRealtime()
        // Remember the last working config so the boot receiver can restore the tunnel.
        prefs(context).edit().putString("last_config", config).apply()
        val intent = android.content.Intent(context, AlphaVpnService::class.java)
            .setAction(AlphaVpnService.ACTION_START)
            .putExtra(AlphaVpnService.EXTRA_CONFIG, config)
            .putExtra(AlphaVpnService.EXTRA_SOURCE, "приложение")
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
                "model" to (Build.MANUFACTURER + " " + Build.MODEL).trim(),
                "os" to ("Android " + Build.VERSION.RELEASE),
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

    /** Ссылка узла, а не собранный конфиг: по ней интерфейс отмечает выбранный сервер. */
    fun saveLastLink(context: Context, link: String) {
        prefs(context).edit().putString("last_source_link", link).apply()
    }

    fun lastLink(context: Context): String? = prefs(context).getString("last_source_link", null)

    fun disconnect(context: Context) {
        context.startService(
            android.content.Intent(context, AlphaVpnService::class.java)
                .setAction(AlphaVpnService.ACTION_STOP)
                .putExtra(AlphaVpnService.EXTRA_SOURCE, "приложение")
        )
    }

    /**
     * Тот же идентификатор устройства, что уходит в Remnawave заголовком x-hwid.
     * Пригодится и в отчётах: по нему видно, чьё устройство на связи.
     */
    fun deviceHwid(context: Context): String {
        val id = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
        return MessageDigest.getInstance("SHA-256").digest(("alphavpn:" + id).toByteArray())
            .joinToString("") { "%02x".format(it) }.take(32)
    }

    /**
     * Сердцебиение туннеля: пока оно идёт, в админке у устройства горит «в сети».
     * Сеть может быть недоступной — отсутствие ответа не ошибка.
     */
    fun reportPresence(context: Context, connected: Boolean): Boolean {
        val version = appVersion(context)
        val body = JSONObject()
            .put("install_id", trialIdentifier(context))
            .put("connected", connected)
            .put("hwid", deviceHwid(context))
            .put("model", (version["model"] ?: "").toString())
            .put("os", (version["os"] ?: "").toString())
            .put("version_code", version["code"])
            .put("version_name", (version["name"] ?: "").toString())
        val connection = java.net.URL(BuildConfig.BASE_URL + "/api/app/presence")
            .openConnection() as java.net.HttpURLConnection
        connection.requestMethod = "POST"
        connection.connectTimeout = 6_000
        connection.readTimeout = 6_000
        connection.doOutput = true
        connection.setRequestProperty("Content-Type", "application/json")
        connection.setRequestProperty("User-Agent", "AlphaVPN-Android/1.0")
        return try {
            connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            connection.responseCode in 200..299
        } catch (_: Exception) {
            false
        } finally {
            connection.disconnect()
        }
    }

    private fun deviceHeaders(context: Context): Map<String, String> {
        val hwid = deviceHwid(context)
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
