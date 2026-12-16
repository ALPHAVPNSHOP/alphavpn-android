package com.alphavpn.app

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/**
 * Access token lives in Keystore-backed storage. It used to sit in the plain "alphavpn"
 * preferences file, which is readable on a rooted device or through a backup.
 */
object TokenStore {
    private const val FILE = "alphavpn_secure"
    private const val KEY = "token"
    private const val LEGACY_FILE = "alphavpn"
    private const val LEGACY_KEY = "token"

    private fun secure(context: Context): SharedPreferences? = runCatching {
        val key = MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build()
        EncryptedSharedPreferences.create(
            context, FILE, key,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }.getOrNull()

    fun get(context: Context): String? {
        val stored = secure(context)?.getString(KEY, null)
        if (!stored.isNullOrBlank()) return stored
        // First launch after the upgrade: move the old plain token across and shred it.
        val legacy = context.getSharedPreferences(LEGACY_FILE, Context.MODE_PRIVATE)
        val old = legacy.getString(LEGACY_KEY, null) ?: return null
        put(context, old)
        legacy.edit().remove(LEGACY_KEY).apply()
        return old
    }

    fun put(context: Context, token: String) {
        val prefs = secure(context)
        if (prefs != null) {
            prefs.edit().putString(KEY, token).apply()
        } else {
            context.getSharedPreferences(LEGACY_FILE, Context.MODE_PRIVATE)
                .edit().putString(LEGACY_KEY, token).apply()
        }
    }

    fun clear(context: Context) {
        secure(context)?.edit()?.remove(KEY)?.apply()
        context.getSharedPreferences(LEGACY_FILE, Context.MODE_PRIVATE).edit().remove(LEGACY_KEY).apply()
    }

    fun has(context: Context): Boolean = !get(context).isNullOrBlank()
}
