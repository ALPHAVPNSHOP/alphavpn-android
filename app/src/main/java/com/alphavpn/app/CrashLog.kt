package com.alphavpn.app

import java.io.File
import android.content.Context

object CrashLog {
    private lateinit var crashFile: File
    private lateinit var stepFile: File

    fun init(context: Context) {
        crashFile = File(context.filesDir, "crash.log")
        stepFile = File(context.filesDir, "step.txt")
    }

    fun step(stepName: String) {
        try {
            stepFile.writeText(stepName)
        } catch (e: Exception) {
            // РРіРЅРѕСЂРёСЂСѓРµРј РѕС€РёР±РєРё Р·Р°РїРёСЃРё
        }
    }

    fun readCrash(): String? {
        return try {
            if (crashFile.exists()) {
                crashFile.readText()
            } else {
                null
            }
        } catch (e: Exception) {
            null
        }
    }

    fun last(): String? {
        return try {
            if (stepFile.exists()) {
                stepFile.readText()
            } else {
                null
            }
        } catch (e: Exception) {
            null
        }
    }

    fun clear() {
        try {
            if (crashFile.exists()) crashFile.delete()
            if (stepFile.exists()) stepFile.delete()
        } catch (e: Exception) {
            // РРіРЅРѕСЂРёСЂСѓРµРј РѕС€РёР±РєРё СѓРґР°Р»РµРЅРёСЏ
        }
    }
}

/** Local, bounded diagnostic journal. Never store credentials, subscription URLs or config links. */
object AppEventLog {
    private const val FILE_NAME = "alpha-events.log"
    private const val MAX_LINES = 300

    @Synchronized
    fun record(context: Context, type: String, message: String) {
        try {
            val file = File(context.filesDir, FILE_NAME)
            val safe = message
                .replace(Regex("(?i)(https?|ss|vless|vmess|trojan|socks5?)://\\S+"), "[ссылка скрыта]")
                .replace(Regex("(?i)(token|password|secret|access_key)=?[^\\s&]+")) { match -> "${match.groupValues[1]}=[скрыто]" }
                .replace(Regex("\\s+"), " ")
                .take(220)
            val stamp = java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss", java.util.Locale.getDefault()).format(java.util.Date())
            val old = if (file.exists()) file.readLines().takeLast(MAX_LINES - 1) else emptyList()
            file.writeText((old + "[$stamp] [$type] $safe").joinToString("\n", postfix = "\n"))
        } catch (_: Exception) { }
    }

    @Synchronized
    fun read(context: Context): String {
        return try {
            val file = File(context.filesDir, FILE_NAME)
            if (file.exists()) file.readText() else "Журнал пока пуст."
        } catch (_: Exception) { "Не удалось прочитать журнал." }
    }

    @Synchronized
    fun clear(context: Context) {
        try { File(context.filesDir, FILE_NAME).delete() } catch (_: Exception) { }
    }
}
