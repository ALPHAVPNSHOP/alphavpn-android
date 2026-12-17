package com.alphavpn.app

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import java.io.ByteArrayOutputStream

/**
 * Per-app split tunneling. Two modes share one list of packages:
 * MODE_BYPASS — listed apps go around the tunnel (banks, government services);
 * MODE_ONLY — only listed apps go through the tunnel (YouTube, messengers).
 *
 * Only launcher apps are listed — that is what people recognise on screen, and it keeps the app
 * from needing QUERY_ALL_PACKAGES, which Google Play treats as a sensitive permission.
 */
object SplitTunnel {
    private const val PREFS = "alphavpn"
    private const val KEY = "split_bypass"
    private const val KEY_MODE = "split_mode"

    const val MODE_BYPASS = "bypass"
    const val MODE_ONLY = "only"
    private const val MAX = 200
    private const val ICON_PX = 96

    // Packages that must never be cut out of the tunnel: they would break installs and billing.
    private val ALWAYS_TUNNELED = setOf(
        "com.android.vending",
        "com.google.android.packageinstaller",
        "com.android.packageinstaller",
        "com.google.android.gms",
    )

    /**
     * Older builds only knew "everything through the tunnel except the listed apps".
     * Whoever already has a list keeps that meaning; fresh installs start with the
     * allow-list, which is what most people expect from "раздельное туннелирование".
     */
    fun mode(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        when (prefs.getString(KEY_MODE, null)) {
            MODE_ONLY -> return MODE_ONLY
            MODE_BYPASS -> return MODE_BYPASS
        }
        val legacy = prefs.getStringSet(KEY, emptySet()).orEmpty()
        return if (legacy.isEmpty()) MODE_ONLY else MODE_BYPASS
    }

    fun saveMode(context: Context, mode: String): String {
        val clean = if (mode == MODE_ONLY) MODE_ONLY else MODE_BYPASS
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_MODE, clean).apply()
        return clean
    }

    fun selected(context: Context): Set<String> =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getStringSet(KEY, emptySet())?.toSet() ?: emptySet()

    fun save(context: Context, packages: List<String>): Set<String> {
        val clean = packages.map { it.trim() }
            .filter { it.isNotEmpty() && it != context.packageName && it !in ALWAYS_TUNNELED }
            .distinct()
            .take(MAX)
            .toSet()
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putStringSet(KEY, clean).apply()
        return clean
    }

    fun apps(context: Context): List<Map<String, Any>> {
        val pm = context.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val resolved = pm.queryIntentActivities(intent, 0)
        return resolved.asSequence()
            .mapNotNull { it.activityInfo?.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.enabled && it.packageName != context.packageName && it.packageName !in ALWAYS_TUNNELED }
            .map { info ->
                mapOf(
                    "package" to info.packageName,
                    "label" to pm.getApplicationLabel(info).toString(),
                    "system" to (info.flags and ApplicationInfo.FLAG_SYSTEM != 0),
                )
            }
            .sortedBy { (it["label"] as String).lowercase() }
            .toList()
    }

    fun icon(context: Context, pkg: String): ByteArray? = try {
        val drawable = context.packageManager.getApplicationIcon(pkg)
        val bitmap = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, ICON_PX, ICON_PX)
        drawable.draw(canvas)
        ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    } catch (_: Exception) {
        null
    }
}
