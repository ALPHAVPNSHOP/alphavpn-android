package com.alphavpn.app

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.util.Base64
import java.io.ByteArrayOutputStream

/**
 * Per-app split tunneling: only the listed apps go through the tunnel, everything
 * else keeps the plain connection. An empty list means "route everything through VPN".
 *
 * Only launcher apps are listed — that is what people recognise on screen, and it keeps the app
 * from needing QUERY_ALL_PACKAGES, which Google Play treats as a sensitive permission.
 */
object SplitTunnel {
    private const val PREFS = "alphavpn"
    private const val KEY = "split_bypass"
    private const val KEY_MODE = "split_mode"
    private const val MODE_ALLOW = "allow"
    private const val MAX = 200
    private const val ICON_PX = 96

    // Packages that must never be cut out of the tunnel: they would break installs and billing.
    private val ALWAYS_TUNNELED = setOf(
        "com.android.vending",
        "com.google.android.packageinstaller",
        "com.android.packageinstaller",
        "com.google.android.gms",
    )

    fun selected(context: Context): Set<String> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val stored = prefs.getStringSet(KEY, emptySet())?.toSet() ?: emptySet()
        if (prefs.getString(KEY_MODE, null) == MODE_ALLOW) return stored
        // Списки, собранные при режиме «мимо VPN», означали обратное. В новом смысле они
        // пустили бы через туннель только их, то есть выключили бы VPN для всего остального.
        prefs.edit().putStringSet(KEY, emptySet()).putString(KEY_MODE, MODE_ALLOW).apply()
        return emptySet()
    }

    fun save(context: Context, packages: List<String>): Set<String> {
        val clean = packages.map { it.trim() }
            .filter { it.isNotEmpty() && it != context.packageName && it !in ALWAYS_TUNNELED }
            .distinct()
            .take(MAX)
            .toSet()
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putStringSet(KEY, clean).putString(KEY_MODE, MODE_ALLOW).apply()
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

    private val iconCache = HashMap<String, String>()

    /** PNG в base64: ByteArray через мост в JS не передаётся, картинка приходила пустой. */
    fun iconDataUri(context: Context, pkg: String): String? = synchronized(iconCache) {
        iconCache[pkg]?.let { return it }
        val bytes = icon(context, pkg) ?: return null
        val uri = "data:image/png;base64," + Base64.encodeToString(bytes, Base64.NO_WRAP)
        if (iconCache.size > 400) iconCache.clear()
        iconCache[pkg] = uri
        uri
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
