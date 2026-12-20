package com.alphavpn.app

import android.net.Uri
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject

object XrayConfig {
    const val SOCKS_PORT = 10808

    /**
     * Имя узла превращаем в адрес средствами Android. Ядро собрано без cgo, и его
     * собственный резолвер не видит DNS-серверы системы: соединение с узлом по имени
     * молча не устанавливается. Для TLS/Reality имя остаётся в serverName.
     */
    private fun resolveHost(host: String): String {
        if (host.isEmpty() || host.contains(':') || host.matches(Regex("^[0-9.]+$"))) return host
        return try {
            java.net.InetAddress.getByName(host)?.hostAddress ?: host
        } catch (_: Throwable) {
            host
        }
    }

    /** vless://, vmess://, trojan://, ss:// -> JSON-конфиг Xray */
    fun build(link: String, logDir: String = ""): String {
        val proxy = when (link.substringBefore("://", "").lowercase()) {
            "vless" -> vlessProxy(link)
            "vmess" -> vmessProxy(link)
            "trojan" -> trojanProxy(link)
            "ss" -> shadowsocksProxy(link)
            else -> throw ApiException("Этот протокол пока не поддерживается")
        }
        val socksIn = JSONObject()
            .put("tag", "socks-in")
            .put("listen", "127.0.0.1")
            .put("port", SOCKS_PORT)
            .put("protocol", "socks")
            .put("settings", JSONObject().put("auth", "noauth").put("udp", true))
            .put("sniffing", JSONObject().put("enabled", true)
                .put("destOverride", JSONArray().put("http").put("tls")).put("routeOnly", true))

        // UDP/443 — это QUIC. Через туннель он теряется, и видео встаёт через пару
        // секунд; блокируем его, чтобы приложения сразу шли по TCP.
        val routing = JSONObject().put("domainStrategy", "AsIs").put("rules", JSONArray().put(
            JSONObject().put("type", "field").put("network", "udp")
                .put("port", "443").put("outboundTag", "block")
        ))

        val log = JSONObject().put("loglevel", "info")
        if (logDir.isNotEmpty()) {
            // Ошибки ядра — единственное место, где видно, почему не поднимается соединение с узлом.
            log.put("error", "$logDir/xray.log").put("access", "none")
        }

        return JSONObject()
            .put("log", log)
            .put("routing", routing)
            .put("inbounds", JSONArray().put(socksIn))
            .put("outbounds", JSONArray()
                .put(proxy)
                .put(JSONObject().put("tag", "direct").put("protocol", "freedom"))
                .put(JSONObject().put("tag", "block").put("protocol", "blackhole")))
            .toString()
    }

    private fun vlessProxy(link: String): JSONObject {
        val u = Uri.parse(link)
        val uuid = u.userInfo ?: throw ApiException("Некорректная ссылка сервера")
        val host = u.host ?: throw ApiException("Некорректная ссылка сервера")
        val port = if (u.port > 0) u.port else 443
        val q: (String) -> String = { key -> u.getQueryParameter(key) ?: "" }

        val net = networkName(q("type"))
        val sec = q("security").ifEmpty { "none" }
        val user = JSONObject().put("id", uuid).put("encryption", "none").put("level", 8)
        if (q("flow").isNotEmpty()) user.put("flow", q("flow"))

        return JSONObject()
            .put("tag", "proxy")
            .put("protocol", "vless")
            .put("settings", JSONObject().put("vnext", JSONArray().put(JSONObject()
                .put("address", resolveHost(host)).put("port", port)
                .put("users", JSONArray().put(user)))))
            .put("streamSettings", streamSettings(net, sec, q, host))
    }

    /** vmess://base64({"add":..,"port":..,"id":..,"net":..}) */
    private fun vmessProxy(link: String): JSONObject {
        val raw = link.substringAfter("://", "").substringBefore("#").trim()
        val json = try {
            JSONObject(decodeBase64(raw).toString(Charsets.UTF_8).trim())
        } catch (_: Exception) {
            throw ApiException("Некорректная vmess-ссылка")
        }
        val host = json.optString("add")
        val uuid = json.optString("id")
        if (host.isEmpty() || uuid.isEmpty()) throw ApiException("Некорректная vmess-ссылка")
        val port = json.optString("port").toIntOrNull() ?: 443
        val net = networkName(json.optString("net"))
        val sec = if (json.optString("tls").equals("tls", true)) "tls" else "none"
        val q: (String) -> String = { key ->
            when (key) {
                "sni" -> json.optString("sni").ifEmpty { json.optString("host") }
                "host" -> json.optString("host")
                "path" -> json.optString("path")
                "alpn" -> json.optString("alpn")
                "fp" -> json.optString("fp")
                "serviceName" -> json.optString("path")
                else -> ""
            }
        }
        val user = JSONObject()
            .put("id", uuid)
            .put("alterId", json.optString("aid").toIntOrNull() ?: 0)
            .put("security", json.optString("scy").ifEmpty { "auto" })
            .put("level", 8)

        return JSONObject()
            .put("tag", "proxy")
            .put("protocol", "vmess")
            .put("settings", JSONObject().put("vnext", JSONArray().put(JSONObject()
                .put("address", resolveHost(host)).put("port", port)
                .put("users", JSONArray().put(user)))))
            .put("streamSettings", streamSettings(net, sec, q, host))
    }

    /** trojan://password@host:port?security=tls&sni=..&type=ws&path=.. */
    private fun trojanProxy(link: String): JSONObject {
        val u = Uri.parse(link)
        val password = u.userInfo ?: throw ApiException("Некорректная trojan-ссылка")
        val host = u.host ?: throw ApiException("Некорректная trojan-ссылка")
        val port = if (u.port > 0) u.port else 443
        val q: (String) -> String = { key -> u.getQueryParameter(key) ?: "" }
        val net = networkName(q("type"))
        val sec = q("security").ifEmpty { "tls" }
        val server = JSONObject()
            .put("address", resolveHost(host)).put("port", port)
            .put("password", password).put("level", 8)

        return JSONObject()
            .put("tag", "proxy")
            .put("protocol", "trojan")
            .put("settings", JSONObject().put("servers", JSONArray().put(server)))
            .put("streamSettings", streamSettings(net, sec, q, host))
    }

    /** ss://base64(method:password)@host:port или ss://base64(method:password@host:port) */
    private fun shadowsocksProxy(link: String): JSONObject {
        val body = link.substringAfter("://", "").substringBefore("#").substringBefore("?").trim()
        val at = body.lastIndexOf('@')
        val credentials: String
        val hostPort: String
        if (at > 0) {
            val decoded = decodeBase64(body.substring(0, at)).toString(Charsets.UTF_8)
            credentials = if (decoded.contains(':')) decoded else body.substring(0, at)
            hostPort = body.substring(at + 1)
        } else {
            val decoded = decodeBase64(body).toString(Charsets.UTF_8)
            if (!decoded.contains('@')) throw ApiException("Некорректная ss-ссылка")
            credentials = decoded.substringBeforeLast('@')
            hostPort = decoded.substringAfterLast('@')
        }
        val method = credentials.substringBefore(':')
        val password = credentials.substringAfter(':', "")
        val host = hostPort.substringBeforeLast(':')
        if (method.isEmpty() || host.isEmpty()) throw ApiException("Некорректная ss-ссылка")
        val port = hostPort.substringAfterLast(':').toIntOrNull() ?: 8388
        val server = JSONObject()
            .put("address", resolveHost(host)).put("port", port)
            .put("method", method).put("password", password).put("level", 8)

        return JSONObject()
            .put("tag", "proxy")
            .put("protocol", "shadowsocks")
            .put("settings", JSONObject().put("servers", JSONArray().put(server)))
            .put("streamSettings", JSONObject().put("network", "tcp"))
    }

    private fun streamSettings(net: String, sec: String, q: (String) -> String, host: String): JSONObject {
        val stream = JSONObject().put("network", net).put("security", sec)

        when (sec) {
            "reality" -> stream.put("realitySettings", JSONObject()
                .put("serverName", q("sni"))
                .put("fingerprint", q("fp").ifEmpty { "chrome" })
                .put("publicKey", q("pbk"))
                .put("shortId", q("sid"))
                .put("spiderX", q("spx")))
            "tls" -> {
                val tls = JSONObject()
                    .put("serverName", q("sni").ifEmpty { host })
                    .put("fingerprint", q("fp").ifEmpty { "chrome" })
                if (q("alpn").isNotEmpty()) tls.put("alpn", JSONArray(q("alpn").split(",")))
                stream.put("tlsSettings", tls)
            }
        }

        when (net) {
            "ws" -> {
                val ws = JSONObject().put("path", q("path").ifEmpty { "/" })
                if (q("host").isNotEmpty()) ws.put("headers", JSONObject().put("Host", q("host")))
                stream.put("wsSettings", ws)
            }
            "grpc" -> stream.put("grpcSettings", JSONObject()
                .put("serviceName", q("serviceName"))
                .put("multiMode", q("mode") == "multi"))
            "httpupgrade" -> stream.put("httpupgradeSettings", JSONObject()
                .put("path", q("path").ifEmpty { "/" })
                .put("host", q("host")))
            "xhttp", "splithttp" -> {
                val x = JSONObject()
                    .put("path", q("path").ifEmpty { "/" })
                    .put("host", q("host"))
                if (q("mode").isNotEmpty()) x.put("mode", q("mode"))
                if (q("extra").isNotEmpty()) {
                    try { x.put("extra", JSONObject(q("extra"))) } catch (_: Exception) { }
                }
                stream.put("xhttpSettings", x)
            }
        }
        return stream
    }

    private fun networkName(raw: String): String = when (val t = raw.ifEmpty { "tcp" }) {
        "raw" -> "tcp"
        else -> t
    }

    private fun decodeBase64(value: String): ByteArray {
        val clean = value.trim()
        return try {
            Base64.decode(clean, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)
        } catch (_: Exception) {
            try {
                Base64.decode(clean, Base64.DEFAULT)
            } catch (_: Exception) {
                clean.toByteArray()
            }
        }
    }
}
