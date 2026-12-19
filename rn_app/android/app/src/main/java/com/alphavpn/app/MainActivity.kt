package com.alphavpn.app

import android.os.Bundle
import com.facebook.react.ReactActivity
import com.facebook.react.ReactActivityDelegate
import com.facebook.react.defaults.DefaultReactActivityDelegate

class MainActivity : ReactActivity() {

  override fun getMainComponentName(): String = "AlphaVpn"

  override fun createReactActivityDelegate(): ReactActivityDelegate =
      DefaultReactActivityDelegate(this, mainComponentName)

  /** null вместо savedInstanceState: иначе восстановление фрагментов ломает старт. */
  override fun onCreate(savedInstanceState: Bundle?) {
    CrashDump.stage(this, "activity.onCreate")
    super.onCreate(null)
  }
}
