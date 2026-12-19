package com.alphavpn.app

import android.app.Application
import android.util.Log
import com.facebook.react.PackageList
import com.facebook.react.ReactApplication
import com.facebook.react.ReactHost
import com.facebook.react.ReactNativeApplicationEntryPoint.loadReactNative
import com.facebook.react.defaults.DefaultReactHost.getDefaultReactHost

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
    CrashDump.stage(this, "application.onCreate")
    try { QuestReminder.schedule(this) } catch (_: Throwable) { }
    installCrashHandler()
    loadReactNative(this)
    CrashDump.stage(this, "react native загружен")
  }

  private fun installCrashHandler() {
    val previous = Thread.getDefaultUncaughtExceptionHandler()
    Thread.setDefaultUncaughtExceptionHandler { thread, error ->
      CrashDump.fatal(this, Log.getStackTraceString(error))
      previous?.uncaughtException(thread, error)
    }
  }
}
