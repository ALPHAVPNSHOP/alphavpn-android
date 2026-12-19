package com.alphavpn.app

import android.content.ContentValues
import android.content.Context
import android.os.Environment
import android.provider.MediaStore
import java.io.File

/**
 * Диагностика старта: метки фаз и стектрейс падения складываем в «Загрузки».
 * Без этого падение до первого экрана нечем измерить — logcat недоступен,
 * а внутренняя папка приложения на Android 11+ не открывается файловым менеджером.
 */
object CrashDump {
    private const val PUBLIC_NAME = "alphavpn-crash.txt"
    private const val STAGES_NAME = "boot.txt"

    /** Метка фазы: «что успело произойти» на момент падения. */
    @Synchronized
    fun stage(context: Context, name: String) {
        append(context, "${System.currentTimeMillis()} $name")
    }

    /** Стектрейс Java/Kotlin-падения. */
    @Synchronized
    fun fatal(context: Context, trace: String) {
        val body = buildString {
            appendLine("Стектрейс:")
            appendLine(trace.trim())
        }
        append(context, body)
    }

    @Synchronized
    fun clear(context: Context) {
        try {
            File(context.filesDir, STAGES_NAME).delete()
        } catch (_: Throwable) {
        }
        try {
            context.contentResolver.delete(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                "${MediaStore.MediaColumns.DISPLAY_NAME}=?",
                arrayOf(PUBLIC_NAME),
            )
        } catch (_: Throwable) {
        }
    }

    private fun append(context: Context, line: String) {
        val stages = try {
            File(context.filesDir, STAGES_NAME).readLines()
        } catch (_: Throwable) {
            emptyList()
        } + line
        try {
            File(context.filesDir, STAGES_NAME).writeText(stages.joinToString("\n"))
        } catch (_: Throwable) {
        }
        publish(context, stages)
    }

    private fun publish(context: Context, stages: List<String>) {
        val text = buildString {
            appendLine("AlphaVPN ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
            appendLine(stages.joinToString("\n"))
            appendLine()
        }
        try {
            val resolver = context.contentResolver
            resolver.delete(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                "${MediaStore.MediaColumns.DISPLAY_NAME}=?",
                arrayOf(PUBLIC_NAME),
            )
            val values =
                ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, PUBLIC_NAME)
                    put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return
            resolver.openOutputStream(uri)?.use { it.write(text.toByteArray()) }
        } catch (_: Throwable) {
        }
    }
}
