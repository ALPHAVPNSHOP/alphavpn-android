package com.alphavpn.app

import android.content.Context
import android.content.res.Configuration
import android.content.res.Resources
import android.os.Build
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLDecoder
import java.net.URLEncoder
import java.util.Locale
import java.util.TimeZone
import kotlin.math.pow
import kotlin.math.sqrt
import kotlin.math.round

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
        // Java по умолчанию просит text/html, а сервер на такой Accept отдаёт страницу
        // вместо JSON/ссылок подписки. Без явного Accept подписка приходит HTML-ом.
        c.setRequestProperty("Accept", "application/json, text/plain, */*")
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

    /** GET /api/push/pending -> сообщения рассылки, которые этот пользователь ещё не видел. */
    fun pushPending(token: String?, headers: Map<String, String>): JSONArray {
        val c = open(BuildConfig.BASE_URL + "/api/push/pending", "GET", token, headers)
        val text = readBody(c)
        if (c.responseCode !in 200..299) return JSONArray()
        return JSONObject(text).optJSONArray("messages") ?: JSONArray()
    }

    /** POST /api/push/seen -> сообщение больше не показывать на этом устройстве. */
    fun pushSeen(token: String?, headers: Map<String, String>, ids: List<Int>) {
        val c = open(BuildConfig.BASE_URL + "/api/push/seen", "POST", token, headers)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use { it.write(JSONObject().put("ids", JSONArray(ids)).toString().toByteArray()) }
        readBody(c)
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

    /** Параметры устройства для карточки пробного доступа в админке. */
    private fun deviceModel(): String =
        (Build.MANUFACTURER + " " + Build.MODEL).trim().filter { it.code in 32..126 }

    private fun deviceLocale(): String = Locale.getDefault().toString().replace('_', '-')

    private fun deviceScreen(): String {
        val m = Resources.getSystem().displayMetrics
        return m.widthPixels.toString() + "x" + m.heightPixels + " @ " + m.densityDpi + "dpi"
    }

    private fun deviceLocales(): String =
        (0 until android.os.LocaleList.getDefault().size())
            .map { android.os.LocaleList.getDefault().get(it).toLanguageTag() }
            .joinToString(",")

    private fun carrierName(context: Context): String = try {
        val tm = context.getSystemService(Context.TELEPHONY_SERVICE) as? android.telephony.TelephonyManager
        (tm?.networkOperatorName ?: "").take(40)
    } catch (_: Exception) {
        ""
    }

    private fun looksLikeEmulator(): Boolean {
        val marks = listOf("generic", "emulator", "goldfish", "ranchu", "google_sdk", "sdk_gphone")
        val hay = (Build.FINGERPRINT + " " + Build.HARDWARE + " " + Build.PRODUCT + " " + Build.MODEL).lowercase(Locale.ROOT)
        return marks.any { hay.contains(it) }
    }

    /** Максимально полный набор сведений об устройстве: всё, что доступно без разрешений. */
    private fun deviceFacts(context: Context): JSONObject {
        val facts = JSONObject()
        val cfg = context.resources.configuration
        val dm = context.resources.displayMetrics
        val pkg = try {
            context.packageManager.getPackageInfo(context.packageName, 0)
        } catch (_: Exception) {
            null
        }
        val mem = android.app.ActivityManager.MemoryInfo()
        (context.getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager)?.getMemoryInfo(mem)
        val disk = try {
            android.os.StatFs(context.filesDir.absolutePath)
        } catch (_: Exception) {
            null
        }
        val gib = 1024L * 1024L * 1024L

        facts.put("model", deviceModel())
        facts.put("manufacturer", Build.MANUFACTURER)
        facts.put("brand", Build.BRAND)
        facts.put("device", Build.DEVICE)
        facts.put("product", Build.PRODUCT)
        facts.put("board", Build.BOARD)
        facts.put("hardware", Build.HARDWARE)
        facts.put("build_id", Build.ID)
        facts.put("build_type", Build.TYPE)
        facts.put("build_tags", Build.TAGS)
        facts.put("security_patch", Build.VERSION.SECURITY_PATCH)
        facts.put("android", Build.VERSION.RELEASE)
        facts.put("sdk", Build.VERSION.SDK_INT)
        facts.put("abis", Build.SUPPORTED_ABIS.joinToString(","))
        facts.put("cores", Runtime.getRuntime().availableProcessors())
        facts.put("ram_mb", mem.totalMem / (1024L * 1024L))
        facts.put("disk_total_gb", if (disk != null) disk.blockCountLong * disk.blockSizeLong / gib else 0L)
        facts.put("disk_free_gb", if (disk != null) disk.availableBlocksLong * disk.blockSizeLong / gib else 0L)
        facts.put("app_pkg", context.packageName)
        facts.put("app_version", pkg?.versionName ?: "")
        facts.put("app_code", pkg?.longVersionCode ?: 0L)
        facts.put("installer", if (Build.VERSION.SDK_INT >= 30) {
            try {
                context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName ?: ""
            } catch (_: Exception) {
                ""
            }
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getInstallerPackageName(context.packageName) ?: ""
        })
        facts.put("first_install", (pkg?.firstInstallTime ?: 0L) / 1000)
        facts.put("last_update", (pkg?.lastUpdateTime ?: 0L) / 1000)
        facts.put("locale", deviceLocale())
        facts.put("locales", deviceLocales())
        facts.put("tz", TimeZone.getDefault().id)
        facts.put("font_scale", round(cfg.fontScale.toDouble() * 100) / 100)
        facts.put("night", (cfg.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES)
        facts.put("orientation", if (cfg.orientation == Configuration.ORIENTATION_LANDSCAPE) "landscape" else "portrait")
        facts.put("sw_dp", cfg.smallestScreenWidthDp)
        facts.put("density", round(dm.density.toDouble() * 100) / 100)
        facts.put("screen", deviceScreen())
        facts.put("screen_inches", round(
            sqrt((dm.widthPixels / dm.densityDpi.toDouble()).pow(2) + (dm.heightPixels / dm.densityDpi.toDouble()).pow(2)) * 10
        ) / 10)
        facts.put("carrier", carrierName(context))
        facts.put("emulator", looksLikeEmulator())
        return facts
    }

    /** POST /api/guest/trial -> отдельная гостевая подписка; не затрагивает аккаунт и заказы. */
    fun guestTrial(context: Context, installId: String, accessKey: String): GuestTrial {
        val c = open(BuildConfig.BASE_URL + "/api/guest/trial", "POST", null, null)
        c.doOutput = true
        c.setRequestProperty("Content-Type", "application/json")
        c.outputStream.use {
            it.write(JSONObject().put("install_id", installId).put("access_key", accessKey)
                .put("model", deviceModel())
                .put("os", "Android " + Build.VERSION.RELEASE)
                .put("app_version", BuildConfig.VERSION_NAME + " (" + BuildConfig.VERSION_CODE + ")")
                .put("locale", deviceLocale())
                .put("screen", deviceScreen())
                .put("device", deviceFacts(context))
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
        // Ссылка подписки отдаёт страницу подписки на Accept: text/html — нужен явный text/plain.
        val c = open(url, "GET", null, deviceHeaders + ("Accept" to "text/plain"))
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
