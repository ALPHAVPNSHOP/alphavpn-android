package com.alphavpn.app

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit

/**
 * Background poller for the server message queue. WorkManager survives reboots and doze, so this
 * replaces a push service without asking the user for anything or shipping Firebase keys.
 */
class PushWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = try {
        PushClient.sync(applicationContext)
        Result.success()
    } catch (e: Exception) {
        Result.retry()
    }

    companion object {
        private const val PERIODIC = "alphavpn_push_periodic"
        private const val NOW = "alphavpn_push_now"

        fun schedule(context: Context) {
            val request = PeriodicWorkRequestBuilder<PushWorker>(6, TimeUnit.HOURS)
                .setConstraints(network())
                .build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                PERIODIC, ExistingPeriodicWorkPolicy.KEEP, request,
            )
        }

        /** Called when the app opens: a fresh message should not wait for the next 6-hour tick. */
        fun syncNow(context: Context) {
            val request = OneTimeWorkRequestBuilder<PushWorker>().setConstraints(network()).build()
            WorkManager.getInstance(context).enqueueUniqueWork(NOW, ExistingWorkPolicy.REPLACE, request)
        }

        private fun network() = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
    }
}
