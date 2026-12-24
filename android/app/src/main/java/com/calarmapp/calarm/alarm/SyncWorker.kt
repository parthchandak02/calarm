package com.calarmapp.calarm.alarm

import android.content.Context
import android.provider.CalendarContract
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.calarmapp.calarm.data.ScheduleRepository
import java.util.concurrent.TimeUnit

/**
 * Keeps alarms current while the app is closed: re-arms when the calendar provider changes,
 * and on a periodic safety net in case a change notification is missed.
 */
class SyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val synced = runCatching { ScheduleRepository(applicationContext).sync() }.isSuccess
        if (!tags.contains(TAG_CONTENT)) return if (synced) Result.success() else Result.retry()
        // Even after a failed sync, or changes went unnoticed until the app was opened. Appended,
        // because KEEP would see this running request and enqueue nothing; success, because work
        // appended to a failed request never runs.
        enqueueContentTrigger(applicationContext, ExistingWorkPolicy.APPEND_OR_REPLACE)
        if (!synced) syncNow(applicationContext)
        return Result.success()
    }

    companion object {
        private const val PERIODIC = "calarm-periodic-sync"
        private const val CONTENT = "calarm-calendar-change"
        private const val NOW = "calarm-sync-now"
        private const val TAG_CONTENT = "content-trigger"

        fun schedule(context: Context) {
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                PERIODIC,
                ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<SyncWorker>(1, TimeUnit.HOURS).build(),
            )
            enqueueContentTrigger(context, ExistingWorkPolicy.KEEP)
        }

        fun syncNow(context: Context) {
            WorkManager.getInstance(context)
                .enqueueUniqueWork(NOW, ExistingWorkPolicy.REPLACE, OneTimeWorkRequestBuilder<SyncWorker>().build())
        }

        /** A content-URI trigger fires once, so each run enqueues the next. */
        private fun enqueueContentTrigger(context: Context, policy: ExistingWorkPolicy) {
            val constraints = Constraints.Builder()
                .addContentUriTrigger(CalendarContract.CONTENT_URI, true)
                .setTriggerContentUpdateDelay(5, TimeUnit.SECONDS)
                .setTriggerContentMaxDelay(1, TimeUnit.MINUTES)
                .build()
            WorkManager.getInstance(context).enqueueUniqueWork(
                CONTENT,
                policy,
                OneTimeWorkRequestBuilder<SyncWorker>().setConstraints(constraints).addTag(TAG_CONTENT).build(),
            )
        }
    }
}
