package com.alphavpn.app

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * In-app update: download the APK, check its hash and hand it to the system installer.
 *
 * Android always shows a confirmation sheet before installing unless the caller is a device
 * owner, so the flow is "one tap": everything up to the sheet is automatic. On managed devices
 * the session is committed with USER_ACTION_NOT_REQUIRED and the update installs on its own.
 *
 * A committed session answers with STATUS_PENDING_USER_ACTION, and the app has to start the
 * intent it carries — otherwise the sheet never appears and the session quietly expires. That
 * launch lives in InstallResultReceiver.
 */
object UpdateInstaller {
    private const val TAG = "AlphaVPN-Update"
    private const val APK = "alphavpn-update.apk"
    private const val PART = "alphavpn-update.part"
    private const val PREFS = "alphavpn"
    private const val LAST_RESULT = "update_last_result"

    const val ACTION_INSTALL_RESULT = "com.alphavpn.app.INSTALL_RESULT"

    const val STAGE_DOWNLOADING = "downloading"
    const val STAGE_VERIFYING = "verifying"
    const val STAGE_PREPARING = "preparing"
    const val STAGE_AWAITING_USER = "awaiting_user"
    const val STAGE_INSTALLED = "installed"
    const val STAGE_FAILED = "failed"

    /** Prefetch and the user's tap must never write the same file at the same time. */
    private val lock = Any()

    @Volatile
    var cancelled = false

    /** Set by VpnModule: turns install stages into JS events. */
    @Volatile
    var listener: ((Map<String, Any?>) -> Unit)? = null

    fun emit(event: String, payload: Map<String, Any?>) {
        val data = HashMap<String, Any?>(payload)
        data["updateEvent"] = event
        try {
            listener?.invoke(data)
        } catch (e: Exception) {
            Log.w(TAG, "update listener failed", e)
        }
    }

    fun stage(name: String) = emit("stage", mapOf("stage" to name))

    fun rememberResult(context: Context, ok: Boolean, message: String) {
        val payload = JSONObject().put("ok", ok).put("message", message).put("at", System.currentTimeMillis())
        // The install can kill the process a moment later, so persist synchronously.
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(LAST_RESULT, payload.toString())
            .commit()
        emit("result", mapOf("ok" to ok, "message" to message))
    }

    /** Result of the previous attempt, read once and cleared — the install may kill the app. */
    fun takeResult(context: Context): Map<String, Any?>? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val raw = prefs.getString(LAST_RESULT, null) ?: return null
        prefs.edit().remove(LAST_RESULT).apply()
        return try {
            val json = JSONObject(raw)
            mapOf(
                "ok" to json.optBoolean("ok"),
                "message" to json.optString("message"),
                "at" to json.optLong("at"),
            )
        } catch (e: Exception) {
            null
        }
    }

    fun describeStatus(status: Int, raw: String): String = when (status) {
        PackageInstaller.STATUS_SUCCESS -> "Обновление установлено"
        PackageInstaller.STATUS_FAILURE_ABORTED -> "Установка отменена"
        PackageInstaller.STATUS_FAILURE_BLOCKED ->
            "Система заблокировала установку. Проверьте Play Protect и разрешение на установку неизвестных приложений."
        PackageInstaller.STATUS_FAILURE_CONFLICT ->
            "Установленная копия подписана другим ключом. Удалите приложение и установите заново с сайта."
        PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
            "Обновление несовместимо с установленной версией."
        PackageInstaller.STATUS_FAILURE_INVALID ->
            "Файл обновления повреждён. Скачайте заново."
        PackageInstaller.STATUS_FAILURE_STORAGE ->
            "Недостаточно места для установки. Освободите примерно 400 МБ."
        else -> raw.ifBlank { "Установка не удалась (код $status)" }
    }

    private fun describeFailure(e: Exception): String = when {
        e is SecurityException ->
            "Система не разрешила установку. Включите установку неизвестных приложений для AlphaVPN."
        e.message?.contains("ENOSPC", ignoreCase = true) == true ->
            "Недостаточно места для установки. Освободите примерно 400 МБ."
        else -> e.message ?: "Не удалось подготовить установку"
    }

    fun canInstall(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || context.packageManager.canRequestPackageInstalls()

    fun openInstallPermission(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        try {
            context.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (e: Exception) {
            try {
                context.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            } catch (_: Exception) {
                Log.w(TAG, "no settings screen for install permission", e)
            }
        }
    }

    /** Prefetching 160 MB on mobile data would cost the user real money, so only Wi-Fi counts. */
    fun isOnWifi(context: Context): Boolean {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? android.net.ConnectivityManager
            ?: return false
        val network = manager.activeNetwork ?: return false
        val caps = manager.getNetworkCapabilities(network) ?: return false
        return caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) &&
            !manager.isActiveNetworkMetered
    }

    fun isSilentInstallAllowed(context: Context): Boolean {
        val dpm = context.getSystemService(Context.DEVICE_POLICY_SERVICE) as? android.app.admin.DevicePolicyManager
        return dpm?.isDeviceOwnerApp(context.packageName) == true
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read <= 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** Cached APK for [sha], or null when nothing usable is on disk. */
    private fun cached(context: Context, sha: String): File? {
        val file = File(context.cacheDir, APK)
        if (!file.exists() || file.length() == 0L) return null
        if (sha.isBlank()) return file
        return if (sha256(file).equals(sha, ignoreCase = true)) file else null
    }

    fun download(context: Context, url: String, sha: String, onProgress: (Long, Long) -> Unit): File =
        synchronized(lock) { downloadLocked(context, url, sha, onProgress) }

    private fun downloadLocked(context: Context, url: String, sha: String, onProgress: (Long, Long) -> Unit): File {
        cancelled = false
        cached(context, sha)?.let {
            onProgress(it.length(), it.length())
            return it
        }

        stage(STAGE_DOWNLOADING)
        val target = File(context.cacheDir, APK)
        val part = File(context.cacheDir, PART)
        if (part.exists()) part.delete()

        var connection: HttpURLConnection? = null
        try {
            var current = url
            var hops = 0
            while (true) {
                val conn = URL(current).openConnection() as HttpURLConnection
                conn.connectTimeout = 15000
                conn.readTimeout = 30000
                conn.instanceFollowRedirects = false
                conn.setRequestProperty("User-Agent", "AlphaVPN-Updater")
                connection = conn
                val code = conn.responseCode
                if (code in 300..399) {
                    val next = conn.getHeaderField("Location") ?: throw IllegalStateException("Редирект без адреса")
                    current = if (next.startsWith("http")) next else URL(URL(current), next).toString()
                    conn.disconnect()
                    if (++hops > 5) throw IllegalStateException("Слишком много редиректов")
                    continue
                }
                if (code != 200) throw IllegalStateException("Сервер вернул $code")
                break
            }

            val total = connection!!.contentLengthLong
            connection!!.inputStream.use { input ->
                part.outputStream().use { out ->
                    val buffer = ByteArray(64 * 1024)
                    var done = 0L
                    var reported = 0L
                    while (true) {
                        if (cancelled) throw IllegalStateException("Загрузка отменена")
                        val read = input.read(buffer)
                        if (read <= 0) break
                        out.write(buffer, 0, read)
                        done += read
                        if (done - reported >= 512 * 1024) {
                            reported = done
                            onProgress(done, if (total > 0) total else done)
                        }
                    }
                    onProgress(done, if (total > 0) total else done)
                }
            }
        } catch (e: Exception) {
            part.delete()
            throw e
        } finally {
            connection?.disconnect()
        }

        if (sha.isNotBlank()) {
            stage(STAGE_VERIFYING)
            if (!sha256(part).equals(sha, ignoreCase = true)) {
                part.delete()
                throw IllegalStateException("Файл скачался повреждённым, попробуйте ещё раз")
            }
        }
        if (target.exists()) target.delete()
        if (!part.renameTo(target)) throw IllegalStateException("Не удалось сохранить обновление")
        return target
    }

    /** SHA-256 of the certificate an APK is signed with, or null when it cannot be read. */
    private fun signerSha256(info: android.content.pm.PackageInfo?): String? {
        val cert = info?.signingInfo?.apkContentsSigners?.firstOrNull() ?: return null
        return MessageDigest.getInstance("SHA-256").digest(cert.toByteArray())
            .joinToString("") { "%02x".format(it) }
    }

    /**
     * An update must carry the same signing key as the installed app. Android would reject a
     * foreign key anyway, but with a bare "app not installed" message; checking here explains why.
     */
    fun signerMatches(context: Context, apk: File): Boolean {
        return try {
            val flags = android.content.pm.PackageManager.GET_SIGNING_CERTIFICATES
            val own = signerSha256(context.packageManager.getPackageInfo(context.packageName, flags))
            val incoming = signerSha256(context.packageManager.getPackageArchiveInfo(apk.absolutePath, flags))
            own != null && own == incoming
        } catch (e: Exception) {
            Log.w(TAG, "signer check failed", e)
            false
        }
    }

    private var activityRef: java.lang.ref.WeakReference<Activity>? = null

    /** Экран, с которого запускаем установку: из него показываем системное подтверждение. */
    fun noteActivity(activity: Activity?) {
        if (activity != null) activityRef = java.lang.ref.WeakReference(activity)
    }

    fun liveActivity(): Activity? = activityRef?.get()

    fun install(context: Context, activity: Activity?, apk: File) {
        if (!signerMatches(context, apk)) {
            stage(STAGE_FAILED)
            throw IllegalStateException("Обновление подписано другим ключом — установка отменена")
        }
        noteActivity(activity)
        // Сессия установщика копирует APK в своё хранилище, пока приложение на экране.
        // Дальше система ставит файл сама и не зависит от нашего процесса: при передаче
        // через content:// она читает файл из приложения и встаёт, если его выгрузили.
        if (installViaSession(context, apk)) return
        openInstaller(context, activity, apk)
    }

    /** true — сессия создана и передана системе, дальше она сама спросит подтверждение. */
    private fun installViaSession(context: Context, apk: File): Boolean {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        if (isSilentInstallAllowed(context)) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val sessionId = try {
            installer.createSession(params)
        } catch (e: Exception) {
            Log.w(TAG, "cannot create install session", e)
            return false
        }
        try {
            installer.openSession(sessionId).use { session ->
                stage(STAGE_PREPARING)
                apk.inputStream().use { input ->
                    session.openWrite("base.apk", 0, apk.length()).use { out ->
                        input.copyTo(out, 64 * 1024)
                        session.fsync(out)
                    }
                }
                val result = Intent(ACTION_INSTALL_RESULT).setPackage(context.packageName)
                var flags = PendingIntent.FLAG_UPDATE_CURRENT
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags = flags or PendingIntent.FLAG_MUTABLE
                val pending = PendingIntent.getBroadcast(context, sessionId, result, flags)
                session.commit(pending.intentSender)
            }
            stage(STAGE_AWAITING_USER)
            return true
        } catch (e: Exception) {
            Log.w(TAG, "install session failed", e)
            try {
                installer.abandonSession(sessionId)
            } catch (_: Exception) {
            }
            return false
        }
    }

    /** Системное окно установки из активного экрана: единственный путь, который не блокируется. */
    fun openInstaller(context: Context, activity: Activity?, apk: File) {
        noteActivity(activity)
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.updates", apk)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        stage(STAGE_AWAITING_USER)
        try {
            if (activity != null) {
                activity.startActivity(intent)
            } else {
                context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        } catch (e: Exception) {
            stage(STAGE_FAILED)
            throw IllegalStateException(describeFailure(e), e)
        }
    }

    /** Кнопка «Открыть установщик»: файл уже на диске, скачивать заново не нужно. */
    fun openCached(context: Context, activity: Activity?, sha: String) {
        val file = cached(context, sha)
            ?: File(context.cacheDir, APK).takeIf { it.exists() && it.length() > 0L }
            ?: throw IllegalStateException("Файл обновления не найден. Нажмите «Обновить» ещё раз.")
        openInstaller(context, activity, file)
    }

    @Volatile
    private var installing = false

    fun installCachedOrDownloaded(
        context: Context,
        activity: Activity?,
        url: String,
        sha: String,
        onProgress: (Long, Long) -> Unit,
    ) {
        if (installing) throw IllegalStateException("Установка уже идёт")
        installing = true
        try {
            install(context, activity, download(context, url, sha, onProgress))
        } finally {
            installing = false
        }
    }
}
