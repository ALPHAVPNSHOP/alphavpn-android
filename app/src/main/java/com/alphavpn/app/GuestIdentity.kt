package com.alphavpn.app

import android.content.Context
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Stable guest identity encrypted with an AES-GCM key held by Android Keystore. */
object GuestIdentity {
    private const val PREFS = "alphavpn_guest_identity"
    private const val KEY_ALIAS = "alphavpn_guest_identity_v1"
    private const val INSTALL = "install_id"
    private const val ACCESS = "access_key"
    private const val SUBSCRIPTION_URL = "subscription_url"

    data class Values(val installId: String, val accessKey: String)

    @Synchronized
    fun getOrCreate(context: Context): Values {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val savedInstall = prefs.getString(INSTALL, null)
        val savedAccess = prefs.getString(ACCESS, null)
        if (!savedInstall.isNullOrBlank() && !savedAccess.isNullOrBlank()) {
            return Values(decrypt(savedInstall), decrypt(savedAccess))
        }

        // Android ID is scoped to this app-signing key, Android user and device.
        // Deriving both values from it lets a fresh install recover the same guest trial.
        // Keep existing random identities untouched for users who already activated a trial.
        val androidId = Settings.Secure.getString(context.contentResolver, Settings.Secure.ANDROID_ID)
            ?.takeIf { it.isNotBlank() && it != "9774d56d682e549c" }
        val installId: String
        val accessKey: String
        if (androidId != null) {
            fun stableValue(label: String): String {
                val digest = MessageDigest.getInstance("SHA-256")
                    .digest(("alphavpn-guest-v1:$label:$androidId").toByteArray(Charsets.UTF_8))
                return Base64.encodeToString(digest, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
            }
            installId = stableValue("install")
            accessKey = stableValue("access")
        } else {
            installId = UUID.randomUUID().toString()
            val random = ByteArray(32).also { SecureRandom().nextBytes(it) }
            accessKey = Base64.encodeToString(random, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
        }
        val ok = prefs.edit()
            .putString(INSTALL, encrypt(installId))
            .putString(ACCESS, encrypt(accessKey))
            .commit()
        if (!ok) throw IllegalStateException("Не удалось сохранить гостевой доступ на устройстве")
        return Values(installId, accessKey)
    }

    /** Persist the guest subscription URL encrypted with the same Keystore key. */
    @Synchronized
    fun saveSubscriptionUrl(context: Context, url: String) {
        require(url.startsWith("https://", ignoreCase = true)) { "Некорректная ссылка гостевой подписки" }
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val ok = prefs.edit().putString(SUBSCRIPTION_URL, encrypt(url)).commit()
        if (!ok) throw IllegalStateException("Не удалось сохранить гостевую подписку")
    }

    @Synchronized
    fun getSubscriptionUrl(context: Context): String? {
        val encrypted = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(SUBSCRIPTION_URL, null) ?: return null
        return decrypt(encrypted).takeIf { it.startsWith("https://", ignoreCase = true) }
    }

    private fun secretKey(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }

        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build()
        )
        return generator.generateKey()
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val combined = cipher.iv + encrypted
        return Base64.encodeToString(combined, Base64.NO_WRAP)
    }

    private fun decrypt(value: String): String {
        val combined = Base64.decode(value, Base64.NO_WRAP)
        require(combined.size > 12) { "Повреждены данные гостевого доступа" }
        val iv = combined.copyOfRange(0, 12)
        val encrypted = combined.copyOfRange(12, combined.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(encrypted), Charsets.UTF_8)
    }
}
