package com.alphavpn.app

import android.content.Context
import android.content.SharedPreferences
import android.util.Log
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/**
 * Picks an API address that actually answers.
 *
 * Some carriers block alphavpnshop.ru by SNI: the TCP handshake succeeds, then
 * the connection stalls right after ClientHello. The app therefore probes the
 * known addresses, caches the first one that replies, and re-resolves whenever
 * a request fails.
 */
object Hosts {
    private const val TAG = "AlphaVPN/hosts"
    private const val PREFS = "alphavpn_hosts"
    private const val KEY_BASE = "base"
    private const val KEY_PUBLISHED = "published"
    private const val PROBE_CONNECT_MS = 3000
    private const val PROBE_READ_MS = 4000
    private const val REPROBE_MS = 10 * 60 * 1000L

    /** Shared with the backend (HOSTS_SIGN_KEY); guards the published list. */
    private const val SIGN_KEY = "7f3c1d94b0a6e2581c4d9f77ab3e5c6082d1f4ba97e35c6d0a8b1e2f3c4d5e6f"

    private val seed = listOf(
        BuildConfig.BASE_URL,
        "https://alphavpn.publicvm.com",
        "https://179-253-146-15.sslip.io",
    )

    @Volatile
    private var current: String? = null

    @Volatile
    private var lastProbe = 0L

    private var prefs: SharedPreferences? = null
    private val lock = Any()

    fun init(context: Context) {
        prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        current = prefs?.getString(KEY_BASE, null)
    }

    /** Base URL for API calls: the cached host, or the build default before the first probe. */
    val base: String
        get() = current ?: BuildConfig.BASE_URL

    /**
     * Resolves on first use and re-probes in the background when the answer is old,
     * so a host that was unblocked later is picked up without restarting the app.
     */
    fun ensure() {
        if (current == null) {
            resolve()
        } else if (System.currentTimeMillis() - lastProbe > REPROBE_MS) {
            Thread { resolve() }.start()
        }
    }

    /** Drops the cached address after a failed request, so the next call resolves again. */
    fun invalidate() {
        synchronized(lock) {
            current = null
            prefs?.edit()?.remove(KEY_BASE)?.apply()
        }
    }

    /**
     * Probes candidate addresses and caches the first one answering /api/health.
     * Returns that address, or null when nothing is reachable.
     */
    fun resolve(extra: List<String> = emptyList()): String? = synchronized(lock) {
        val candidates = LinkedHashSet<String>()
        current?.let { candidates.add(it) }
        extra.forEach { candidates.add(it) }
        published().forEach { candidates.add(it) }
        seed.forEach { candidates.add(it) }

        val hit = candidates.firstOrNull { probe(it) }
        if (hit == null) {
            Log.w(TAG, "no reachable address out of ${candidates.size}")
        } else {
            current = hit
            lastProbe = System.currentTimeMillis()
            prefs?.edit()?.putString(KEY_BASE, hit)?.apply()
            Log.i(TAG, "resolved $hit")
            refreshPublished(hit)
        }
        hit
    }

    /** Trims a raw address and rejects anything that is not plain http(s). */
    fun normalize(raw: String): String? {
        val value = raw.trim().trimEnd('/')
        if (value.isEmpty()) return null
        if (!value.startsWith("https://") && !value.startsWith("http://")) return null
        return value
    }

    private fun probe(host: String): Boolean = try {
        val c = URL("$host/api/health").openConnection() as HttpURLConnection
        c.requestMethod = "GET"
        c.connectTimeout = PROBE_CONNECT_MS
        c.readTimeout = PROBE_READ_MS
        c.setRequestProperty("User-Agent", "AlphaVPN-Android/1.0")
        val code = c.responseCode
        c.disconnect()
        code in 200..299
    } catch (e: Exception) {
        false
    }

    private fun published(): List<String> =
        prefs?.getString(KEY_PUBLISHED, null)
            ?.split('\n')
            ?.mapNotNull { normalize(it) }
            ?: emptyList()

    /**
     * Fetches /api/hosts.json from a reachable host so the server can publish new
     * addresses without an app update. A list with a bad signature is ignored.
     */
    private fun refreshPublished(host: String) {
        val body = try {
            val c = URL("$host/api/hosts.json").openConnection() as HttpURLConnection
            c.requestMethod = "GET"
            c.connectTimeout = PROBE_CONNECT_MS
            c.readTimeout = PROBE_READ_MS
            c.setRequestProperty("User-Agent", "AlphaVPN-Android/1.0")
            c.inputStream.bufferedReader().use { it.readText() }
        } catch (e: Exception) {
            return
        }
        val hosts = parseSigned(body) ?: return
        prefs?.edit()?.putString(KEY_PUBLISHED, hosts.joinToString("\n"))?.apply()
    }

    private fun parseSigned(body: String): List<String>? = try {
        val json = JSONObject(body)
        val payload = json.getString("payload")
        if (!json.getString("sig").equals(hmac(payload), ignoreCase = true)) {
            null
        } else {
            JSONObject(payload).optJSONArray("hosts")?.let { array ->
                (0 until array.length()).mapNotNull { normalize(array.optString(it)) }
            }
        }
    } catch (e: Exception) {
        null
    }

    private fun hmac(payload: String): String {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(SIGN_KEY.toByteArray(Charsets.UTF_8), "HmacSHA256"))
        return mac.doFinal(payload.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it.toInt() and 0xFF) }
    }
}
