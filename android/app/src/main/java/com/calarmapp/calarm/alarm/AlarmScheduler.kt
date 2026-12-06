package com.calarmapp.calarm.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.edit
import com.calarmapp.calarm.core.AlarmGrouping
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.CountdownWindow
import com.calarmapp.calarm.ui.MainActivity
import java.time.Instant

/**
 * Hands rings to AlarmManager with `setAlarmClock`: exact, exempt from Doze, and shown as the
 * next alarm in the status bar and on the lock screen. It is the Android equivalent of what
 * AlarmKit gives the iOS app. Each ring may also get a countdown card shortly before it.
 */
class AlarmScheduler(private val context: Context) {
    private val alarmManager = context.getSystemService(AlarmManager::class.java)
    private val ledger = context.getSharedPreferences("calarm-alarms", Context.MODE_PRIVATE)

    fun canScheduleExact(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()

    /** Cancels every alarm this app set last time and sets the new plan. Returns how many rings were set. */
    fun replaceAll(groups: List<AlarmGrouping.Group>, lead: CountdownLead, now: Instant = Instant.now()): Int {
        val previous = ledger.getStringSet(KEY_SCHEDULED, emptySet()).orEmpty()
        val rings = groups.associateBy { it.primary.key }
        val starts = CountdownWindow.starts(groups.map { it.fireTime }, lead, now)
        val cards = groups.zip(starts).mapNotNull { (group, start) -> start?.let { CARD_PREFIX + group.primary.key to (group to it) } }.toMap()
        val wanted = rings.keys + cards.keys
        (previous - wanted).forEach { cancel(it) }
        if (!canScheduleExact()) {
            ledger.edit { putStringSet(KEY_SCHEDULED, emptySet()) }
            AlarmNotifications.dismissCountdown(context)
            return 0
        }
        var count = 0
        for ((key, group) in rings) {
            if (runCatching { setRing(key, group.title, group.fireTime, group.primary.start) }.isSuccess) count++
        }
        val dueNow = cards.values.filter { (_, start) -> !start.isAfter(now) }.minByOrNull { (group, _) -> group.fireTime }
        if (dueNow != null) {
            AlarmNotifications.showCountdown(context, dueNow.first.title, dueNow.first.fireTime)
        } else {
            AlarmNotifications.dismissCountdown(context)
        }
        for ((key, pair) in cards) {
            val (group, start) = pair
            if (start.isAfter(now)) runCatching { setCard(key, group.title, group.fireTime, start) }
        }
        ledger.edit { putStringSet(KEY_SCHEDULED, wanted) }
        return count
    }

    fun snooze(title: String, eventStart: Instant, minutes: Int, now: Instant = Instant.now()) {
        if (!canScheduleExact()) return
        setRing("snooze|${now.toEpochMilli()}", title, now.plusSeconds(minutes * 60L), eventStart)
    }

    /** Rings in [TEST_RING_SECONDS]; the button label reads the same constant. */
    fun testRing(now: Instant = Instant.now()) {
        if (!canScheduleExact()) return
        setRing("test|${now.toEpochMilli()}", "Test alarm", now.plusSeconds(TEST_RING_SECONDS), now.plusSeconds(TEST_RING_SECONDS))
    }

    private fun setRing(key: String, title: String, fireTime: Instant, eventStart: Instant) {
        val showIntent = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        alarmManager.setAlarmClock(
            AlarmManager.AlarmClockInfo(fireTime.toEpochMilli(), showIntent),
            broadcast(key, AlarmReceiver.ACTION_RING, title, eventStart, fireTime, PendingIntent.FLAG_UPDATE_CURRENT)!!,
        )
    }

    /** A plain exact alarm: the card is a courtesy, so it must not show as the next alarm clock. */
    private fun setCard(key: String, title: String, fireTime: Instant, start: Instant) {
        alarmManager.setExactAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            start.toEpochMilli(),
            broadcast(key, AlarmReceiver.ACTION_COUNTDOWN, title, Instant.EPOCH, fireTime, PendingIntent.FLAG_UPDATE_CURRENT)!!,
        )
    }

    private fun cancel(key: String) {
        val action = if (key.startsWith(CARD_PREFIX)) AlarmReceiver.ACTION_COUNTDOWN else AlarmReceiver.ACTION_RING
        broadcast(key, action, "", Instant.EPOCH, Instant.EPOCH, PendingIntent.FLAG_NO_CREATE)?.let {
            alarmManager.cancel(it)
            it.cancel()
        }
    }

    private fun broadcast(key: String, action: String, title: String, eventStart: Instant, fireTime: Instant, flags: Int): PendingIntent? {
        val intent = Intent(context, AlarmReceiver::class.java)
            .setAction(action)
            .setData(Uri.Builder().scheme("calarm").authority("alarm").appendPath(key).build())
            .putExtra(AlarmReceiver.EXTRA_TITLE, title)
            .putExtra(AlarmReceiver.EXTRA_EVENT_START, eventStart.toEpochMilli())
            .putExtra(AlarmReceiver.EXTRA_FIRE_TIME, fireTime.toEpochMilli())
        return PendingIntent.getBroadcast(context, 0, intent, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    companion object {
        private const val KEY_SCHEDULED = "scheduledKeys"
        private const val CARD_PREFIX = "card|"
        const val TEST_RING_SECONDS = 10L
    }
}
