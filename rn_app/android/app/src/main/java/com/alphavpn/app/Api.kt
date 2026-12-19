package com.alphavpn.app

import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder

class ApiException(message: String) : Exception(message)

data class Server(val name: String, val link: String)
data class SubInfo(val servers: List<Server>, val usedBytes: Long, val totalBytes: Long, val expireEpoch: Long)
data class GuestTrial(val subscriptionUrl: String, val expiresAt: String, val days: Int, val deviceLimit: Int)

object Api {
    private const val UA = "AlphaVPN-Android/1.0"

    private fun open(url: String, method: String, token: String?, extra: Map<String, String>?): HttpURLConnection {
        val c = URL(url).openConnection() as HttpURLConnection
        c.requestMethod = method
        c.connectTimeout = 15000
        c.readTimeout = 20000
        c.setRequestProperty("User-Agent", UA)
        if (token != null) c.setRequestProperty("Authorization", "Bearer $token")
        extra?.forEach { (k, v) -> c.setRequestProperty(k, v) }
        return c
    }

    private fun readBody(c: HttpURLConnection): String {
        val s = if (c.responseCode in 200..299) c.inputStream else c.errorStream
        return s?.bufferedReader()?.use { it.readText() } ?: ""
    }

    /** POST /api/auth/login -> access_token */
    fun login(email: String, password: String): String {
        val c = open(BuildConfig.BASE_URL + "/api/auth/login", "POST", null, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use {
            it.write(JSONObject().put("email", email).put("password", password).toString().toByteArray())
        }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Ошибка входа (${c.responseCode})")
        }
        return JSONObject(text).getString("access_token")
    }

    /** POST /api/auth/app-login -> access_token for the one-time code from the site cabinet. */
    fun loginWithCode(code: String): Pair<String, String> {
        val c = open(BuildConfig.BASE_URL + "/api/auth/app-login", "POST", null, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use {
            it.write(JSONObject().put("code", code).toString().toByteArray(Charsets.UTF_8))
        }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось войти по ссылке (" + c.responseCode + ")")
        }
        val body = JSONObject(text)
        return body.getString("access_token") to (body.optJSONObject("user")?.optString("email") ?: "")
    }

    /** POST /api/auth/register -> create a user account. */
    fun register(email: String, password: String) {
        val c = open(BuildConfig.BASE_URL + "/api/auth/register", "POST", null, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use {
            it.write(JSONObject().put("email", email).put("password", password).toString().toByteArray(Charsets.UTF_8))
        }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось создать аккаунт (" + c.responseCode + ")")
        }
    }

    /** GET /api/plans -> the price list published by the panel. */
    fun plans(): JSONArray {
        val c = open(BuildConfig.BASE_URL + "/api/plans", "GET", null, null)
        val text = readBody(c)
        if (c.responseCode !in 200..299) throw ApiException("Не удалось загрузить тарифы (" + c.responseCode + ")")
        return JSONArray(text)
    }

    /** GET /api/promo/check -> {valid, percent, reason} for a promo code. */
    fun promoCheck(code: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/promo/check?code=" + URLEncoder.encode(code, "UTF-8"), "GET", null, null)
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось проверить промокод (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** POST /api/orders -> create a Platega payment for the signed-in user. */
    fun createOrder(token: String, planId: String, promo: String = ""): JSONObject {
        val headers = promo.trim().takeIf { it.isNotEmpty() }?.let { mapOf("x-promo-code" to it.uppercase()) }
        val c = open(BuildConfig.BASE_URL + "/api/orders", "POST", token, headers)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use {
            it.write(JSONObject()
                .put("plan_id", planId)
                .put("payment_provider", "platega")
                .put("payment_method", 2)
                .toString().toByteArray(Charsets.UTF_8))
        }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось создать заказ (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** GET /api/orders/{id} -> current payment/provisioning status. */
    fun getOrder(token: String, orderId: String): JSONObject {
        require(orderId.matches(Regex("[A-Za-z0-9_-]{1,80}"))) { "Некорректный номер заказа" }
        val c = open(BuildConfig.BASE_URL + "/api/orders/" + orderId, "GET", token, null)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось проверить заказ (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** GET /api/account/orders -> authenticated order history. */
    fun accountOrders(token: String): JSONArray {
        val c = open(BuildConfig.BASE_URL + "/api/account/orders", "GET", token, null)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось загрузить историю заказов (" + c.responseCode + ")")
        return JSONObject(text).optJSONArray("orders") ?: JSONArray()
    }

    /** POST /api/orders/{id}/pay -> payment link again for an order that is still pending. */
    fun payOrder(token: String, orderId: String): JSONObject {
        require(orderId.matches(Regex("[A-Za-z0-9_-]{1,80}"))) { "Некорректный номер заказа" }
        val c = open(BuildConfig.BASE_URL + "/api/orders/" + orderId + "/pay", "POST", token, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write("{}".toByteArray(Charsets.UTF_8)) }
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось открыть оплату (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** GET /api/myip -> exit address as the server sees it; through the tunnel this is the VPN address. */
    fun myIp(): String {
        val c = open(BuildConfig.BASE_URL + "/api/myip", "GET", null, null)
        val text = readBody(c)
        if (c.responseCode !in 200..299) throw ApiException("Не удалось узнать IP (" + c.responseCode + ")")
        return JSONObject(text).optString("ip")
    }

    /** GET /api/me -> the single account response every client prints from. */
    fun me(token: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/me", "GET", token, null)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось загрузить аккаунт (" + c.responseCode + ")")
        return JSONObject(text)
    }

    /** POST /api/account/web-code -> one-time link that opens the web cabinet signed in. */
    fun webCode(token: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/account/web-code", "POST", token, emptyMap())
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось открыть кабинет (" + c.responseCode + ")")
        return JSONObject(text)
    }

    /** GET /api/account/summary -> plan name and device limit for the signed-in account. */
    fun accountSummary(token: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/account/summary", "GET", token, null)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось загрузить тариф (" + c.responseCode + ")")
        return JSONObject(text)
    }

    /** GET /api/account/devices -> devices bound to the subscription plus the device limit. */
    fun devices(token: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/account/devices", "GET", token, null)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось загрузить устройства (" + c.responseCode + ")")
        return JSONObject(text)
    }

    /** POST /api/account/devices/delete -> unbind one device. */
    fun deleteDevice(token: String, hwid: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/account/devices/delete", "POST", token, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write(JSONObject().put("hwid", hwid).toString().toByteArray(Charsets.UTF_8)) }
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось отвязать устройство (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** POST /api/auth/forgot-password -> sends the reset link to the account email. */
    fun forgotPassword(email: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/auth/forgot-password", "POST", null, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write(JSONObject().put("email", email.trim()).toString().toByteArray(Charsets.UTF_8)) }
        val text = readBody(c)
        if (c.responseCode == 429) throw ApiException("Слишком много запросов. Попробуйте позже.")
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось отправить письмо (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** GET /api/quests -> quest list with bonus usage for the current account or install. */
    fun quests(token: String?, headers: Map<String, String>): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/quests", "GET", token, headers)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("Войдите в аккаунт или активируйте бесплатный доступ")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось загрузить квесты (" + c.responseCode + ")")
        return JSONObject(text)
    }

    /** POST /api/quests/claim -> extend the subscription for the finished quest. */
    /** Отметка «квест начат»: сервер выдаёт одноразовый токен для начисления. */
    fun startQuest(token: String?, headers: Map<String, String>, questId: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/quests/start", "POST", token, headers)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write(JSONObject().put("quest_id", questId).toString().toByteArray()) }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось начать квест (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    fun claimQuest(
        token: String?,
        headers: Map<String, String>,
        questId: String,
        startToken: String? = null,
    ): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/quests/claim", "POST", token, headers)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        val body = JSONObject().put("quest_id", questId)
        if (!startToken.isNullOrEmpty()) body.put("token", startToken)
        c.outputStream.use { it.write(body.toString().toByteArray()) }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось начислить бонус (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** POST /api/quests/referral/apply -> pay the invite bonus to both sides. */
    fun applyReferral(token: String?, headers: Map<String, String>, code: String): JSONObject {
        require(code.matches(Regex("[A-Za-z0-9]{4,16}"))) { "Код приглашения состоит из букв и цифр" }
        val c = open(BuildConfig.BASE_URL + "/api/quests/referral/apply", "POST", token, headers)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write(JSONObject().put("code", code.lowercase()).toString().toByteArray()) }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось применить код (" + c.responseCode + ")")
        }
        return JSONObject(text)
    }

    /** GET /api/support/tickets -> тикеты текущего аккаунта. */
    fun supportList(token: String, headers: Map<String, String>): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/support/tickets", "GET", token, headers)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("Войдите в аккаунт, чтобы видеть историю обращений")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось загрузить обращения (${c.responseCode})")
        return JSONObject(text)
    }

    /** POST /api/support/tickets -> {id, token, status}; token нужен гостю для переписки. */
    fun supportCreate(token: String?, headers: Map<String, String>, subject: String, message: String, email: String): JSONObject {
        val c = open(BuildConfig.BASE_URL + "/api/support/tickets", "POST", token, headers)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        val payload = JSONObject().put("subject", subject).put("message", message)
        if (email.isNotBlank()) payload.put("email", email)
        c.outputStream.use { it.write(payload.toString().toByteArray(Charsets.UTF_8)) }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось отправить обращение (${c.responseCode})")
        }
        return JSONObject(text)
    }

    /** GET /api/support/tickets/{id}?token= -> тикет и переписка. */
    fun supportTicket(token: String?, headers: Map<String, String>, ticketId: String, guestToken: String?): JSONObject {
        val query = if (guestToken.isNullOrBlank()) "" else "?token=" + URLEncoder.encode(guestToken, "UTF-8")
        val c = open(
            BuildConfig.BASE_URL + "/api/support/tickets/" + URLEncoder.encode(ticketId, "UTF-8") + query,
            "GET", token, headers,
        )
        val text = readBody(c)
        if (c.responseCode == 404) throw ApiException("Обращение не найдено")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось открыть обращение (${c.responseCode})")
        return JSONObject(text)
    }

    /** POST /api/support/tickets/{id}/messages?token= */
    fun supportReply(token: String?, headers: Map<String, String>, ticketId: String, message: String, guestToken: String?): JSONObject {
        val query = if (guestToken.isNullOrBlank()) "" else "?token=" + URLEncoder.encode(guestToken, "UTF-8")
        val c = open(
            BuildConfig.BASE_URL + "/api/support/tickets/" + URLEncoder.encode(ticketId, "UTF-8") + "/messages" + query,
            "POST", token, headers,
        )
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write(JSONObject().put("message", message).toString().toByteArray(Charsets.UTF_8)) }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            throw ApiException(detail ?: "Не удалось отправить сообщение (${c.responseCode})")
        }
        return JSONObject(text)
    }

    /** GET /api/auth/me -> authenticated user profile. */
    fun currentUserEmail(token: String): String {
        val c = open(BuildConfig.BASE_URL + "/api/auth/me", "GET", token, null)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось получить профиль (" + c.responseCode + ")")
        val user = JSONObject(text).optJSONObject("user")
            ?: throw ApiException("Сервер не вернул данные профиля")
        return user.optString("email").trim().also {
            if (it.isBlank()) throw ApiException("Email аккаунта не найден")
        }
    }

    /** POST /api/guest/trial -> отдельная гостевая подписка; не затрагивает аккаунт и заказы. */
    fun guestTrial(installId: String, accessKey: String): GuestTrial {
        val c = open(BuildConfig.BASE_URL + "/api/guest/trial", "POST", null, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use {
            it.write(JSONObject().put("install_id", installId).put("access_key", accessKey)
                .toString().toByteArray(Charsets.UTF_8))
        }
        val text = readBody(c)
        if (c.responseCode !in 200..299) {
            val detail = try { JSONObject(text).opt("detail") as? String } catch (_: Exception) { null }
            val message = when (c.responseCode) {
                404 -> "Гостевой доступ пока не включён на сервере"
                409 -> "Ключ гостевого доступа не совпадает. Обратитесь в поддержку."
                410 -> "Бесплатный период завершён. Войдите в аккаунт или оформите подписку."
                429 -> "Слишком много запросов. Попробуйте позже."
                else -> detail ?: "Не удалось получить гостевой доступ (${c.responseCode})"
            }
            throw ApiException(message)
        }
        val json = JSONObject(text)
        val url = json.optString("subscription_url")
        if (url.isBlank()) throw ApiException("Сервер не вернул ссылку гостевой подписки")
        return GuestTrial(
            subscriptionUrl = url,
            expiresAt = json.optString("expires_at"),
            days = json.optInt("days", 3),
            deviceLimit = json.optInt("device_limit", 1)
        )
    }

    /** GET /api/account/orders -> subscription_url последнего оплаченного заказа */
    fun subscriptionUrl(token: String): String {
        val c = open(BuildConfig.BASE_URL + "/api/account/orders", "GET", token, null)
        val text = readBody(c)
        if (c.responseCode == 401) throw ApiException("SESSION")
        if (c.responseCode !in 200..299) throw ApiException("Не удалось получить подписку (${c.responseCode})")
        val orders = JSONObject(text).getJSONArray("orders")
        for (i in 0 until orders.length()) {
            val o = orders.getJSONObject(i)
            val url = if (o.isNull("subscription_url")) "" else o.getString("subscription_url")
            if (o.optString("status") == "paid" && url.isNotEmpty()) return url
        }
        throw ApiException("Активная подписка не найдена. Оформите тариф на сайте.")
    }

    /** Скачивает подписку Remnawave. Заголовки x-hwid и др. нужны для учёта устройств. */
    fun fetchSubscription(url: String, deviceHeaders: Map<String, String>): SubInfo {
        val c = open(url, "GET", null, deviceHeaders)
        val raw = readBody(c).trim()
        if (c.responseCode !in 200..299) throw ApiException("Сервер подписки вернул ${c.responseCode}")

        val info = c.getHeaderField("subscription-userinfo") ?: ""
        fun num(key: String): Long =
            Regex("$key=(\\d+)").find(info)?.groupValues?.get(1)?.toLongOrNull() ?: 0L
        val expire = num("expire")

        // Read expiry metadata before validating server entries. Expired trial
        // subscriptions may legitimately return an empty/stub server list.
        if (expire > 0 && System.currentTimeMillis() / 1000L >= expire) {
            throw ApiException("Подписка истекла.")
        }

        val text = if (raw.contains("://")) raw else decodeBase64(raw)
        val all = text.lines().map { it.trim() }
            .filter { it.startsWith("vless://") }
            .map { Server(nameOf(it), it) }

        val real = all.filterNot { isStub(it) }
        if (real.isEmpty()) throw ApiException(explain(all.firstOrNull()?.name ?: ""))

        return SubInfo(real, num("upload") + num("download"), num("total"), expire)
    }

    /** Measures reachability of the AlphaVPN API without changing account or VPN state. */
    fun checkReachability(): Long {
        val started = System.nanoTime()
        val c = URL(BuildConfig.BASE_URL + "/openapi.json").openConnection() as HttpURLConnection
        try {
            c.requestMethod = "HEAD"
            c.connectTimeout = 7000
            c.readTimeout = 7000
            c.setRequestProperty("User-Agent", UA)
            val code = c.responseCode
            if (code !in 200..499) throw ApiException("Сервер AlphaVPN ответил: $code")
            return ((System.nanoTime() - started) / 1_000_000L).coerceAtLeast(1L)
        } finally {
            c.disconnect()
        }
    }

    private fun decodeBase64(s: String): String {
        val t = s.replace('-', '+').replace('_', '/')
        val padded = t + "=".repeat((4 - t.length % 4) % 4)
        return try { String(Base64.decode(padded, Base64.DEFAULT)) } catch (_: Exception) { "" }
    }

    private fun nameOf(link: String): String {
        val i = link.indexOf('#')
        if (i >= 0) return try { URLDecoder.decode(link.substring(i + 1), "UTF-8") } catch (_: Exception) { link.substring(i + 1) }
        return "Сервер"
    }

    private fun isStub(s: Server): Boolean =
        s.link.contains("@0.0.0.0:") ||
        Regex("(?i)not supported|limit of devices|expired|disabled|limited|no hosts|check hosts|check internal")
            .containsMatchIn(s.name)

    private fun explain(name: String): String {
        val n = name.lowercase()
        return when {
            "device" in n -> "Достигнут лимит устройств. Удалите ненужное устройство в личном кабинете на сайте."
            "expired" in n -> "Подписка истекла. Продлите её на сайте."
            "not supported" in n -> "Сервер не принял устройство. Обновите приложение."
            "disabled" in n -> "Подписка отключена. Обратитесь в поддержку."
            "limited" in n -> "Исчерпан трафик. Обратитесь в поддержку."
            else -> "Нет доступных серверов. $name".trim()
        }
    }
}
