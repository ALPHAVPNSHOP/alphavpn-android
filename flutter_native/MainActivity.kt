package com.alphavpn.app

import android.app.Activity
import android.content.Intent
import android.net.VpnService
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var methods: MethodChannel? = null
    private var events: EventChannel.EventSink? = null
    private var pendingConfig: String? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methods = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "alphavpn/native")
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "alphavpn/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) { events = sink }
            override fun onCancel(arguments: Any?) { events = null }
        })
        AlphaVpnService.listener = { state, message ->
            runOnUiThread { events?.success(mapOf("connected" to state, "error" to message)) }
        }
        methods?.setMethodCallHandler { call, result ->
            when (call.method) {
                "bootstrap" -> result.success(NativeApi.bootstrap(this))
                "refresh" -> Thread {
                    try { val value = NativeApi.refresh(this); runOnUiThread { result.success(value) } }
                    catch (e: Exception) { runOnUiThread { result.error("API", e.message, null) } }
                }.start()
                "login" -> Thread {
                    try {
                        NativeApi.login(this, call.argument<String>("email") ?: "", call.argument<String>("password") ?: "")
                        runOnUiThread { result.success(true) }
                    } catch (e: Exception) { runOnUiThread { result.error("LOGIN", e.message, null) } }
                }.start()
                "guest" -> Thread {
                    try { NativeApi.guest(this); runOnUiThread { result.success(true) } }
                    catch (e: Exception) { runOnUiThread { result.error("GUEST", e.message, null) } }
                }.start()
                "favorites_get" -> result.success(NativeApi.getFavorites(this))
                "favorites_set" -> {
                    val values = call.argument<List<String>>("values") ?: emptyList()
                    NativeApi.saveFavorites(this, values)
                    result.success(true)
                }
                "logout" -> { NativeApi.logout(this); result.success(true) }
                "disconnect" -> { NativeApi.disconnect(this); result.success(true) }
                "connect" -> {
                    try {
                        val link = call.argument<String>("link") ?: throw IllegalArgumentException("Сервер не выбран")
                        val config = XrayConfig.build(link)
                        val permission = VpnService.prepare(this)
                        if (permission != null) {
                            pendingConfig = config
                            startActivityForResult(permission, REQUEST_VPN)
                            result.success("permission_required")
                        } else {
                            NativeApi.connect(this, config)
                            result.success("started")
                        }
                    } catch (e: Exception) { result.error("VPN", e.message, null) }
                }
                "ping" -> Thread {
                    try { val ms = Api.checkReachability(); runOnUiThread { result.success(ms.toInt()) } }
                    catch (e: Exception) { runOnUiThread { result.error("PING", e.message, null) } }
                }.start()
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_VPN) {
            if (resultCode == Activity.RESULT_OK) {
                pendingConfig?.let { NativeApi.connect(this, it) }
            } else {
                events?.success(mapOf("connected" to false, "error" to "Разрешение на VPN не предоставлено"))
            }
            pendingConfig = null
        }
    }

    companion object { private const val REQUEST_VPN = 7412 }
}
