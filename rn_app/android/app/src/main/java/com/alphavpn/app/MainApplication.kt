package com.alphavpn.app

import android.app.Application
import android.content.ContentValues
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import com.facebook.react.PackageList
import com.facebook.react.ReactApplication
import com.facebook.react.ReactHost
import com.facebook.react.ReactNativeApplicationEntryPoint.loadReactNative
import com.facebook.react.defaults.DefaultReactHost.getDefaultReactHost
import java.io.File

class MainApplication : Application(), ReactApplication {

  override val reactHost: ReactHost by lazy {
    getDefaultReactHost(
      context = applicationContext,
      packageList =
        PackageList(this).packages.apply {
          add(VpnPackage())
        },
    )
  }

  override fun onCreate() {
    super.onCreate()
    installCrashHandler()
    loadReactNative(this)
  }

  /**
   * Падение до первого экрана иначе не увидеть: стектрейс кладём в «Загрузки»,
   * чтобы файл можно было переслать без adb и root.
   */
  private fun installCrashHandler() {
    val previous = Thread.getDefaultUncaughtExceptionHandler()
    Thread.setDefaultUncaughtExceptionHandler { thread, error ->
      saveCrash(Log.getStackTraceString(error))
      previous?.uncaughtException(thread, error)
    }
  }

  private fun saveCrash(trace: String) {
    val text = "AlphaVPN ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})\n$trace\n"
    try {
      File(filesDir, "crash.log").writeText(text)
    } catch (_: Throwable) {
    }
    try {
      val name = "alphavpn-crash.txt"
      val resolver = contentResolver
      resolver.delete(
        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
        "${MediaStore.MediaColumns.DISPLAY_NAME}=?",
        arrayOf(name),
      )
      val values =
        ContentValues().apply {
          put(MediaStore.MediaColumns.DISPLAY_NAME, name)
          put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
          put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
        }
      val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return
      resolver.openOutputStream(uri)?.use { it.write(text.toByteArray()) }
    } catch (_: Throwable) {
    }
  }
}
