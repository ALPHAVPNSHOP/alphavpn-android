package com.alphavpn.app

import android.content.Context
import android.os.Build
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

/**
 * Last-resort crash reporting.
 *
 * A release APK has no debugger attached: an uncaught exception closes the window and the user has
 * nothing to send to support. The handler stores the trace, posts it to the analytics endpoint with
 * short timeouts (best effort, the process is dying anyway) and then lets the crash proceed.
 *
 * A trace that could not be posted stays on disk and is retried on the next launch.
 */
object CrashReporter {
    private const val MAX_DETAIL = 1800
    private const val FILE_NAME = "crash-pending.txt"

    @Volatile
    private var installed = false

    fun install(context: Context) {
        if (installed) return
        installed = true
        val app = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                handle(app, thread, error)
            } catch (_: Throwable) {
            }
            previous?.uncaughtException(thread, error)
        }
        Thread {
            try {
                flush(app)
            } catch (_: Throwable) {
            }
        }.start()
    }

    /** Proves the process started: a missing beacon means the app never reached Application.onCreate. */
    fun beacon(context: Context) {
        Thread {
            try {
                val detail = "v%s (%s) android %d %s %s abis=%s".format(
                    BuildConfig.VERSION_NAME,
                    BuildConfig.VERSION_CODE,
                    Build.VERSION.SDK_INT,
                    Build.MANUFACTURER,
                    Build.MODEL,
                    Build.SUPPORTED_ABIS.joinToString(","),
                )
                send(context, "app_boot", detail)
            } catch (_: Throwable) {
            }
        }.start()
    }

    /** Posts a trace left over from a previous crash, if any. */
    fun flush(context: Context) {
        val file = File(context.filesDir, FILE_NAME)
        if (!file.exists()) return
        val detail = file.readText()
        if (send(context, "crash", detail)) file.delete()
    }

    private fun handle(context: Context, thread: Thread, error: Throwable) {
        val detail = describe(thread, error)
        try {
            File(context.filesDir, FILE_NAME).writeText(detail)
        } catch (_: Throwable) {
        }
        send(context, "crash", detail)
    }

    private fun describe(thread: Thread, error: Throwable): String {
        val trace = StringWriter()
        error.printStackTrace(PrintWriter(trace))
        val header = "v%s (%s) android %d %s %s abis=%s thread=%s".format(
            BuildConfig.VERSION_NAME,
            BuildConfig.VERSION_CODE,
            Build.VERSION.SDK_INT,
            Build.MANUFACTURER,
            Build.MODEL,
            Build.SUPPORTED_ABIS.joinToString(","),
            thread.name,
        )
        return (header + "\n" + trace.toString()).take(MAX_DETAIL)
    }

    private fun send(context: Context, kind: String, detail: String): Boolean = try {
        val headers = NativeApi.apiHeaders(context)
        val connection = URL(BuildConfig.BASE_URL + "/api/analytics/event").openConnection() as HttpURLConnection
        connection.requestMethod = "POST"
        connection.connectTimeout = 3000
        connection.readTimeout = 3000
        connection.doOutput = true
        connection.setRequestProperty("Content-Type", "application/json")
        headers.forEach { (key, value) -> connection.setRequestProperty(key, value) }
        val body = JSONObject().put("kind", kind).put("value", 0).put("detail", detail)
        connection.outputStream.use { it.write(body.toString().toByteArray()) }
        val ok = connection.responseCode in 200..299
        connection.disconnect()
        ok
    } catch (_: Throwable) {
        false
    }
}
