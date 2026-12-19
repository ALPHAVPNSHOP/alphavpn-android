package com.alphavpn.app

import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import com.facebook.react.bridge.Promise
import com.startapp.sdk.adsbase.Ad
import com.startapp.sdk.adsbase.StartAppAd
import com.startapp.sdk.adsbase.StartAppSDK
import com.startapp.sdk.adsbase.adlisteners.AdEventListener
import com.startapp.sdk.adsbase.adlisteners.VideoListener

/**
 * Start.io: только ролик за вознаграждение, который запускает сам пользователь.
 * Автоматический splash и return-ads выключены в манифесте — как в Flutter-версии.
 *
 * Каждый шаг пишется в журнал событий: без этого «ролик не работает» нельзя отличить
 * от «у Start.io нет заполнения в этой стране».
 */
class AdsBridge(private val host: VpnBridge.Host) {

    private var ad: StartAppAd? = null
    private var ready = false
    private var retries = 0

    @Volatile private var initialized = false

    private val main = Handler(Looper.getMainLooper())

    private fun log(text: String) = AppEventLog.record(host.ctx, "РЕКЛАМА", text)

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

    /** Ролик показывается из Activity: с контекстом приложения SDK не может открыть экран. */
    private fun adContext(): Context = host.activity() ?: host.ctx

    /**
     * Start.io инициализируется только на главном потоке: SDK строит UI-обработчики,
     * и вызов из потока JS молча падал в catch — реклама после этого не грузилась никогда.
     */
    fun init(promise: Promise? = null) {
        val id = appId()
        if (id.isEmpty()) {
            log("в сборке нет App ID Start.io")
            promise?.resolveAny(false)
            return
        }
        host.runOnUi {
            try {
                if (!initialized) {
                    StartAppSDK.init(host.ctx, id, false)
                    initialized = true
                    log("Start.io инициализирован, App ID " + id)
                }
                promise?.resolveAny(true)
            } catch (e: Throwable) {
                initialized = false
                log("Start.io не инициализировался: " + (e.message ?: e.javaClass.simpleName))
                promise?.reject("ADS", "Start.io не инициализировался: " + (e.message ?: e.javaClass.simpleName))
            }
        }
    }

    fun loadRewarded(promise: Promise) {
        if (!available()) {
            promise.reject("ADS", "Реклама не подключена: в сборке нет App ID Start.io")
            return
        }
        if (ready && ad != null) {
            promise.resolveAny(true)
            return
        }
        retries = 0
        load(promise)
    }

    private fun load(promise: Promise?) {
        host.runOnUi {
            try {
                if (!initialized) {
                    StartAppSDK.init(host.ctx, appId(), false)
                    initialized = true
                }
                val video = StartAppAd(adContext())
                video.setVideoListener(object : VideoListener {
                    override fun onVideoCompleted() {
                        log("ролик досмотрен до конца")
                        host.emit(mapOf("adEvent" to "completed"))
                    }
                })
                video.loadAd(StartAppAd.AdMode.REWARDED_VIDEO, object : AdEventListener {
                    override fun onReceiveAd(received: Ad) {
                        ad = video
                        ready = true
                        retries = 0
                        log("ролик загружен")
                        host.emit(mapOf("adEvent" to "loaded"))
                    }

                    override fun onFailedToReceiveAd(failed: Ad?) {
                        ready = false
                        ad = null
                        val reason = try {
                            failed?.errorMessage
                        } catch (_: Throwable) {
                            null
                        } ?: "нет заполнения"
                        log("ролик не загрузился: " + reason)
                        host.emit(mapOf("adEvent" to "failed", "message" to reason))
                        scheduleRetry()
                    }
                })
                promise?.resolveAny(true)
            } catch (e: Throwable) {
                ready = false
                ad = null
                log("ошибка загрузки ролика: " + (e.message ?: e.javaClass.simpleName))
                promise?.reject("ADS", e.message ?: "Start.io не смог загрузить ролик")
            }
        }
    }

    /** Пустое заполнение часто приходит волной: три повтора с паузой вытягивают показ. */
    private fun scheduleRetry() {
        if (retries >= 3) {
            // Финальный сигнал: без него экран остаётся в «загружается» до перезапуска.
            log("ролик недоступен: попытки исчерпаны")
            host.emit(mapOf("adEvent" to "unavailable", "message" to "Роликов сейчас нет"))
            return
        }
        retries += 1
        main.postDelayed({ if (!ready) load(null) }, 4000L * retries)
    }

    fun showRewarded(promise: Promise) {
        host.runOnUi {
            val current = ad
            if (current == null || !ready) {
                log("показ отклонён: ролик не загружен")
                promise.reject("ADS", "Ролик ещё не загружен")
                return@runOnUi
            }
            ready = false
            ad = null
            try {
                val shown = current.showAd()
                log(if (shown) "показ ролика начался" else "Start.io не подтвердил показ")
                if (shown) promise.resolveAny(true) else promise.reject("ADS", "Start.io не подтвердил показ ролика")
            } catch (e: Throwable) {
                log("ошибка показа: " + (e.message ?: e.javaClass.simpleName))
                promise.reject("ADS", e.message ?: "Ошибка показа ролика")
            }
        }
    }

    fun isReady(): Boolean = ready
}
