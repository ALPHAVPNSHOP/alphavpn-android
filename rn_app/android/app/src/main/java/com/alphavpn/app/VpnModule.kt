package com.alphavpn.app

import android.app.Activity
import android.content.Intent
import androidx.core.app.ActivityCompat
import com.facebook.react.bridge.ActivityEventListener
import com.facebook.react.bridge.Arguments
import com.facebook.react.bridge.Promise
import com.facebook.react.bridge.ReactApplicationContext
import com.facebook.react.bridge.ReactContextBaseJavaModule
import com.facebook.react.bridge.ReactMethod
import com.facebook.react.bridge.ReadableMap
import com.facebook.react.bridge.UiThreadUtil
import com.facebook.react.modules.core.DeviceEventManagerModule

/**
 * Единственная точка входа из JS в нативное ядро.
 *
 * Один универсальный метод `call(method, params)` вместо 73 отдельных `@ReactMethod`:
 * набор команд остаётся тем же, что был у Flutter-версии, и переносится в TS
 * типизированной обёрткой (src/native).
 */
class VpnModule(private val reactContext: ReactApplicationContext) :
    ReactContextBaseJavaModule(reactContext), ActivityEventListener {

    private val host = object : VpnBridge.Host {
        override val ctx get() = reactContext

        override fun activity(): Activity? = reactContext.currentActivity

        override fun runOnUi(block: () -> Unit) {
            UiThreadUtil.runOnUiThread { block() }
        }

        override fun startActivity(intent: Intent) {
            val act = reactContext.currentActivity
            if (act != null) act.startActivity(intent)
            else reactContext.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }

        override fun startActivityForResult(intent: Intent, code: Int) {
            val act = reactContext.currentActivity
            if (act != null) act.startActivityForResult(intent, code)
            else reactContext.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }

        override fun requestPermissions(permissions: Array<String>, code: Int) {
            val act = reactContext.currentActivity ?: return
            ActivityCompat.requestPermissions(act, permissions, code)
        }

        override fun emit(payload: Map<String, Any?>) {
            @Suppress("UNCHECKED_CAST")
            val map = Arguments.makeNativeMap(payload as Map<String, Any>)
            reactContext
                .getJSModule(DeviceEventManagerModule.RCTDeviceEventEmitter::class.java)
                .emit(EVENT_NAME, map)
        }
    }

    private val bridge = VpnBridge(host)

    init {
        reactContext.addActivityEventListener(this)
        // Этапы установки и её результат иначе не доходили бы до интерфейса: окно
        // обновления показывало полную полосу и молчало.
        UpdateInstaller.listener = { payload -> host.runOnUi { host.emit(payload) } }
    }

    override fun getName(): String = "AlphaVpnNative"

    @ReactMethod
    fun call(method: String, params: ReadableMap?, promise: Promise) {
        @Suppress("UNCHECKED_CAST")
        val args = (params?.toHashMap() ?: HashMap<String, Any>()) as Map<String, Any?>
        bridge.call(method, args, promise)
    }

    override fun onActivityResult(
        activity: Activity,
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ) {
        bridge.onActivityResult(requestCode, resultCode, data)
    }

    override fun onNewIntent(intent: Intent) {
        // alphavpn://add, alphavpn://ref, alphavpn://email-verified в работающем приложении.
        val raw = intent.dataString ?: return
        if (!bridge.handleDeepLink(raw)) {
            VpnBridge.pendingLink = raw
        }
    }

    companion object {
        const val EVENT_NAME = "alphavpnEvent"
    }
}
