package com.alphavpn.app

import android.app.Application
import android.content.Context

/**
 * Installs the crash handler before any ContentProvider runs: WorkManager, Room and the ads SDK
 * initialise at process start, and a crash there closes the app before MainActivity exists.
 *
 * The boot beacon is the only way to tell "the app started and died" from "the app never started".
 */
class AlphaVpnApplication : Application() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        CrashReporter.install(base)
    }

    override fun onCreate() {
        super.onCreate()
        CrashReporter.beacon(this)
    }
}
