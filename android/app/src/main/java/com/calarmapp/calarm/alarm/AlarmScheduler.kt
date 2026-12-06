package com.calarmapp.calarm.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.edit
import com.calarmapp.calarm.core.AlarmGrouping
import com.calarmapp.calarm.ui.MainActivity
import java.time.Instant

/**
 * Hands rings to AlarmManager with `setAlarmClock`: exact, exempt from Doze, and shown as the
 * next alarm in the status bar and on the lock screen. It is the Android equivalent of what
 * AlarmKit gives the iOS app.
 */
class AlarmScheduler(private val context: Context) {
    private val alarmManager = context.getSystemService(AlarmManager::class.java)
    private val ledger = context.getSharedPreferences("calarm-alarms", Context.MODE_PRIVATE)

    fun canScheduleExact(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()

    /** Cancels every ring this app set last time and sets the new plan. Returns how many were set. */
    fun replaceAll(groups: List<AlarmGrouping.Group>): Int {
        val previous = ledger.getStringSet(KEY_SCHEDULED, emptySet()).orEmpty()
        val next = groups.associateBy { it.primary.key }
        (previous - next.keys).forEach { cancel(it) }
        if (!canScheduleExact()) {
            ledger.edit { putStringSet(KEY_SCHEDULED, emptySet()) }
            return 0
        }
        var count = 0
        for ((key, group) in next) {
            val ok = runCatching { set(key, group.title, group.fireTime, group.primary.start) }.isSuccess
            if (ok) count++
        }
        ledger.edit { putStringSet(KEY_SCHEDULED, next.keys) }
        return count
    }

    fun snooze(title: String, eventStart: Instant, minutes: Int, now: Instant = Instant.now()) {
        if (!canScheduleExact()) return
        set("snooze|${now.toEpochMilli()}", title, now.plusSeconds(minutes * 60L), eventStart)
    }

    private fun set(key: String, title: String, fireTime: Instant, eventStart: Instant) {
        val showIntent = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        alarmManager.setAlarmClock(
            AlarmManager.AlarmClockInfo(fireTime.toEpochMilli(), showIntent),
            ringIntent(key, title, eventStart, PendingIntent.FLAG_UPDATE_CURRENT)!!,
        )
    }

    private fun cancel(key: String) {
        ringIntent(key, "", Instant.EPOCH, PendingIntent.FLAG_NO_CREATE)?.let {
            alarmManager.cancel(it)
            it.cancel()
        }
    }

    private fun ringIntent(key: String, title: String, eventStart: Instant, flags: Int): PendingIntent? {
        val intent = Intent(context, AlarmReceiver::class.java)
            .setAction(AlarmReceiver.ACTION_RING)
            .setData(Uri.Builder().scheme("calarm").authority("alarm").appendPath(key).build())
            .putExtra(AlarmReceiver.EXTRA_TITLE, title)
            .putExtra(AlarmReceiver.EXTRA_EVENT_START, eventStart.toEpochMilli())
        return PendingIntent.getBroadcast(context, 0, intent, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    companion object {
        private const val KEY_SCHEDULED = "scheduledKeys"
    }
}
