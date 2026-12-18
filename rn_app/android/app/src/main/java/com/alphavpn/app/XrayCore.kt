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

    @Synchronized
    fun start(ctx: Context, configJson: String) {
        stop()
        Libv2ray.initCoreEnv(ctx.filesDir.absolutePath, "")
        val handler = object : CoreCallbackHandler {
            override fun startup(): Long = 0
            override fun shutdown(): Long = 0
            override fun onEmitStatus(p0: Long, p1: String?): Long = 0
        }
        val c = Libv2ray.newCoreController(handler)
                c.startLoop(configJson, 0)
        controller = c
    }

    @Synchronized
    fun stop() {
        try { controller?.stopLoop() } catch (_: Throwable) { }
        controller = null
    }
}
