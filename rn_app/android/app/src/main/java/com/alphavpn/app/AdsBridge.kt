package com.alphavpn.app

import android.content.pm.PackageManager
import com.facebook.react.bridge.Promise
import com.startapp.sdk.adsbase.Ad
import com.startapp.sdk.adsbase.StartAppAd
import com.startapp.sdk.adsbase.StartAppSDK
import com.startapp.sdk.adsbase.adlisteners.AdEventListener
import com.startapp.sdk.adsbase.adlisteners.VideoListener

/**
 * Start.io: только ролик за вознаграждение, который запускает сам пользователь.
 * Автоматический splash и return-ads выключены в манифесте — как в Flutter-версии.
 */
class AdsBridge(private val host: VpnBridge.Host) {

    private var ad: StartAppAd? = null
    private var ready = false

    @Volatile private var initialized = false

    /** App ID лежит в манифесте; aapt может сохранить его как int, поэтому читаем любой тип. */
    fun appId(): String = try {
        val info = host.ctx.packageManager.getApplicationInfo(host.ctx.packageName, PackageManager.GET_META_DATA)
        when (val raw = info.metaData?.get("com.startapp.sdk.APPLICATION_ID")) {
            is Int -> raw.toString()
            is Long -> raw.toString()
            is String -> raw
            else -> ""
        }.trim().let { if (it == "0") "" else it }
    } catch (e: Exception) {
        ""
    }

    fun available(): Boolean = appId().isNotEmpty()

    /**
     * Start.io инициализируется только на главном потоке: SDK строит UI-обработчики,
     * и вызов из потока JS молча падал в catch — реклама после этого не грузилась никогда.
     */
    fun init(promise: Promise? = null) {
        val id = appId()
        if (id.isEmpty()) {
            promise?.resolveAny(false)
            return
        }
        host.runOnUi {
            try {
                if (!initialized) {
                    StartAppSDK.init(host.ctx, id, false)
                    initialized = true
                }
                promise?.resolveAny(true)
            } catch (e: Throwable) {
                initialized = false
                promise?.reject("ADS", "Start.io не инициализировался: " + (e.message ?: e.javaClass.simpleName))
            }
        }
    }

    fun loadRewarded(promise: Promise) {
        if (!available()) {
            promise.reject("ADS", "Реклама не подключена: в сборке нет App ID Start.io")
            return
        }
        host.runOnUi {
            try {
                if (!initialized) {
                    StartAppSDK.init(host.ctx, appId(), false)
                    initialized = true
                }
                val ad = StartAppAd(host.ctx)
                ad.setVideoListener(object : VideoListener {
                    override fun onVideoCompleted() {
                        host.emit(mapOf("adEvent" to "completed"))
                    }
                })
                ad.loadAd(StartAppAd.AdMode.REWARDED_VIDEO, object : AdEventListener {
                    override fun onReceiveAd(received: Ad) {
                        this@AdsBridge.ad = ad
                        ready = true
                        host.emit(mapOf("adEvent" to "loaded"))
                    }

                    override fun onFailedToReceiveAd(failed: Ad?) {
                        ready = false
                        this@AdsBridge.ad = null
                        host.emit(mapOf("adEvent" to "failed"))
                    }
                })
                promise.resolveAny(true)
            } catch (e: Throwable) {
                promise.reject("ADS", e.message ?: "Start.io не смог загрузить ролик")
            }
        }
    }

    fun showRewarded(promise: Promise) {
        host.runOnUi {
            val current = ad
            if (current == null || !ready) {
                promise.reject("ADS", "Ролик ещё не загружен")
                return@runOnUi
            }
            ready = false
            ad = null
            try {
                val shown = current.showAd()
                if (shown) promise.resolveAny(true) else promise.reject("ADS", "Start.io не подтвердил показ ролика")
            } catch (e: Throwable) {
                promise.reject("ADS", e.message ?: "Ошибка показа ролика")
            }
        }
    }

    fun isReady(): Boolean = ready
}
