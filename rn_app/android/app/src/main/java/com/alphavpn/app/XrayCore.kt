package com.alphavpn.app

import android.content.Context
import libv2ray.CoreCallbackHandler
import libv2ray.CoreController
import libv2ray.Libv2ray

/**
 * Единственное место, зависящее от API libv2ray.aar. Если сборка упадёт здесь,
 * сигнатуры нужно сверить с api-probe.txt (его печатает CI).
 */
object XrayCore {
    private var controller: CoreController? = null

    /** Сообщения ядра: без них причина обрыва на телефоне не видна. */
    private val status = ArrayDeque<String>()

    fun statusTail(limit: Int = 1500): String = synchronized(status) {
        status.joinToString("\n").takeLast(limit)
    }

    @Synchronized
    fun start(ctx: Context, configJson: String): Boolean {
        stop()
        synchronized(status) { status.clear() }
        Libv2ray.initCoreEnv(ctx.filesDir.absolutePath, "")
        val handler = object : CoreCallbackHandler {
            override fun startup(): Long = 0
            override fun shutdown(): Long = 0
            override fun onEmitStatus(p0: Long, p1: String?): Long {
                if (!p1.isNullOrBlank()) synchronized(status) {
                    status.addLast(p1.trim().take(300))
                    while (status.size > 120) status.removeFirst()
                }
                return 0
            }
        }
        val c = Libv2ray.newCoreController(handler)
        var started = false
        try {
            started = when (val r = c.startLoop(configJson, 0)) {
                is Boolean -> r
                is Number -> r.toInt() == 0
                else -> true
            }
        } catch (e: Throwable) {
            synchronized(status) { status.addLast("ядро: ${e.javaClass.simpleName} ${e.message}") }
        }
        controller = c
        return started
    }

    @Synchronized
    fun stop() {
        try { controller?.stopLoop() } catch (_: Throwable) { }
        controller = null
    }
}
