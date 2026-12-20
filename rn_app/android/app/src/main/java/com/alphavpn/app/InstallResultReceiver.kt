package com.alphavpn.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.util.Log

/**
 * Turns PackageInstaller statuses into something the user can read.
 *
 * STATUS_PENDING_USER_ACTION is the important one: the system hands the confirmation screen back
 * to the app and waits for the app to show it. Skipping that step is why an install can flash a
 * window and silently do nothing.
 */
class InstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != UpdateInstaller.ACTION_INSTALL_RESULT) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        val raw = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""

        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            UpdateInstaller.stage(UpdateInstaller.STAGE_AWAITING_USER)
            @Suppress("DEPRECATION")
            val confirmation = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
            if (confirmation == null) {
                UpdateInstaller.rememberResult(context, false, "Система не передала экран подтверждения установки")
                return
            }
            confirmation.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val host = UpdateInstaller.liveActivity()
            try {
                // С живого экрана окно подтверждения открывается всегда; из приёмника
                // Android 10+ может заблокировать запуск и установка молча повиснет.
                (host ?: context).startActivity(confirmation)
            } catch (e: Exception) {
                Log.w("AlphaVPN-Update", "cannot open the installer", e)
                UpdateInstaller.rememberResult(
                    context,
                    false,
                    "Не удалось открыть установщик: ${e.message ?: "неизвестная ошибка"}",
                )
            }
            return
        }

        val message = UpdateInstaller.describeStatus(status, raw)
        val ok = status == PackageInstaller.STATUS_SUCCESS
        UpdateInstaller.stage(if (ok) UpdateInstaller.STAGE_INSTALLED else UpdateInstaller.STAGE_FAILED)
        UpdateInstaller.rememberResult(context, ok, message)
    }
}
