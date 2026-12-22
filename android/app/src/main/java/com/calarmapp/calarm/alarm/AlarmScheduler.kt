package com.calarmapp.calarm.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.edit
import com.calarmapp.calarm.core.AlarmGrouping
import com.calarmapp.calarm.core.AlarmJournal
import com.calarmapp.calarm.core.BootPlan
import com.calarmapp.calarm.core.CountdownLead
import com.calarmapp.calarm.core.ReRing
import com.calarmapp.calarm.core.RingPlan
import com.calarmapp.calarm.data.SharedPrefsStore
import com.calarmapp.calarm.ui.MainActivity
import java.time.Instant

/**
 * Hands rings to AlarmManager with `setAlarmClock`: exact, exempt from Doze, and shown as the
 * next alarm in the status bar and on the lock screen. It is the Android equivalent of what
 * AlarmKit gives the iOS app. Each ring may also get a countdown card shortly before it.
 */
class AlarmScheduler(private val context: Context) {
    private val alarmManager = context.getSystemService(AlarmManager::class.java)
    // Lazy: both are credential-protected, and restore() runs before the first unlock.
    private val ledger by lazy { context.getSharedPreferences("calarm-alarms", Context.MODE_PRIVATE) }
    private val store by lazy { SharedPrefsStore(context) }

    data class Result(val scheduled: Int, val failures: List<String>, val changed: Boolean)

    fun canScheduleExact(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()

    /** Cancels every alarm this app set last time and sets the new plan. */
    fun replaceAll(groups: List<AlarmGrouping.Group>, lead: CountdownLead, now: Instant = Instant.now(), inFlight: Set<String> = emptySet()): Result {
        val previous = ledger.getStringSet(KEY_SCHEDULED, emptySet()).orEmpty()
        val plan = RingPlan.of(groups, lead, previous, now, inFlight)
        plan.toCancel.forEach { cancel(it) }
        val journal = plan.toCancel.filterNot(RingPlan::isCardKey).map {
            AlarmJournal.Entry(AlarmJournal.Kind.CANCELLED, it, now.toEpochMilli())
        }.toMutableList()
        if (!canScheduleExact()) {
            ledger.edit { putStringSet(KEY_SCHEDULED, emptySet()) }
            DirectBootPlan.save(context, emptyList())
            AlarmNotifications.dismissCountdown(context)
            AlarmJournal.record(store, journal, now)
            return Result(0, if (plan.rings.isEmpty()) emptyList() else listOf("Alarm permission is off"), previous.isNotEmpty())
        }
        var count = 0
        val failures = mutableListOf<String>()
        val armed = mutableListOf<RingInfo>()
        for ((key, group) in plan.rings) {
            val info = ringInfo(key, group)
            runCatching { setRing(info) }
                .onSuccess {
                    count++
                    armed += info
                    if (key !in previous) {
                        journal += AlarmJournal.Entry(
                            AlarmJournal.Kind.SCHEDULED, key, now.toEpochMilli(), group.fireTime.toEpochMilli(),
                            group.title, group.members.map { it.occurrenceId }.distinct(),
                        )
                    }
                }
                .onFailure { failures += "${group.title}: ${it.message ?: it.javaClass.simpleName}" }
        }
        val dueNow = plan.showNow
        if (dueNow != null) {
            AlarmNotifications.showCountdown(context, ringInfo(dueNow.group.primary.key, dueNow.group))
        } else {
            AlarmNotifications.dismissCountdown(context)
        }
        for (card in plan.futureCards) {
            runCatching { setCard(card.key, ringInfo(card.group.primary.key, card.group), card.start) }
        }
        ledger.edit { putStringSet(KEY_SCHEDULED, plan.wanted) }
        DirectBootPlan.save(context, BootPlan.replacingPlan(armed.map(RingInfo::toBootRing), DirectBootPlan.load(context), now, plan.held))
        AlarmJournal.record(store, journal, now)
        return Result(count, failures, plan.toCancel.isNotEmpty() || (plan.wanted - previous).isNotEmpty())
    }

    /** May run before the first unlock (snoozed from the lock screen), so the journal is optional. */
    fun snooze(ring: RingInfo, minutes: Int, now: Instant = Instant.now()) {
        if (!canScheduleExact()) return
        setExtraRing(ring.copy(key = "${BootPlan.SNOOZE_PREFIX}${now.toEpochMilli()}", fireTime = now.plusSeconds(minutes * 60L)), now)
    }

    /**
     * Settings → Ring again if unanswered: one more ring for [ring], which just rang out. Set
     * like a snooze, so it survives a reboot and a calendar resync. May run before the first
     * unlock, so the journal is optional.
     */
    fun reRing(ring: RingInfo, option: ReRing.Option, now: Instant = Instant.now()) {
        if (!canScheduleExact()) return
        setExtraRing(ring.copy(key = ReRing.reRingKey(now), fireTime = ReRing.reRingTime(now, option)), now)
    }

    /** A ring outside the calendar plan (snooze, re-ring): kept across reboots, journaled once unlocked. */
    private fun setExtraRing(info: RingInfo, now: Instant) {
        setRing(info)
        DirectBootPlan.add(context, info.toBootRing(), now)
        SharedPrefsStore.storeIfUnlocked(context)?.let { journal ->
            AlarmJournal.record(
                journal,
                listOf(AlarmJournal.Entry(AlarmJournal.Kind.SCHEDULED, info.key, now.toEpochMilli(), info.fireTime.toEpochMilli(), info.title, info.occurrenceIds)),
                now,
            )
        }
    }

    /**
     * Before the first unlock after a reboot: re-sets the saved rings. Touches only AlarmManager,
     * never credential-protected storage. Countdown cards wait for the sync after unlock.
     */
    fun restore(rings: List<RingInfo>) {
        if (!canScheduleExact()) return
        rings.forEach { runCatching { setRing(it) } }
    }

    /** Rings in [TEST_RING_SECONDS]; the button label reads the same constant. Returns why it could not, if it could not. */
    fun testRing(now: Instant = Instant.now()): String? {
        if (!canScheduleExact()) return "Turn on alarm permission for CALarm first."
        val fire = now.plusSeconds(TEST_RING_SECONDS)
        val info = RingInfo("${BootPlan.TEST_PREFIX}${now.toEpochMilli()}", "Test alarm", fire, fire)
        return runCatching { setRing(info) }.fold(
            onSuccess = {
                DirectBootPlan.add(context, info.toBootRing(), now)
                AlarmJournal.record(
                    store,
                    listOf(AlarmJournal.Entry(AlarmJournal.Kind.SCHEDULED, info.key, now.toEpochMilli(), fire.toEpochMilli(), info.title)),
                    now,
                )
                null
            },
            onFailure = { it.message ?: "Could not schedule the test alarm." },
        )
    }

    private fun ringInfo(key: String, group: AlarmGrouping.Group) = RingInfo(
        key = key,
        title = group.title,
        eventStart = group.primary.start,
        fireTime = group.fireTime,
        eventId = group.primary.occurrenceId,
        occurrenceIds = group.members.map { it.occurrenceId }.distinct(),
        calendarColor = group.primary.calendarColor,
    )

    private fun setRing(info: RingInfo) {
        val showIntent = PendingIntent.getActivity(
            context, info.key.hashCode(), MainActivity.openEvent(context, info.eventId),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        alarmManager.setAlarmClock(
            AlarmManager.AlarmClockInfo(info.fireTime.toEpochMilli(), showIntent),
            broadcast(info.key, AlarmReceiver.ACTION_RING, info, PendingIntent.FLAG_UPDATE_CURRENT)!!,
        )
    }

    /** A plain exact alarm: the card is a courtesy, so it must not show as the next alarm clock. */
    private fun setCard(key: String, info: RingInfo, start: Instant) {
        alarmManager.setExactAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            start.toEpochMilli(),
            broadcast(key, AlarmReceiver.ACTION_COUNTDOWN, info, PendingIntent.FLAG_UPDATE_CURRENT)!!,
        )
    }

    private fun cancel(key: String) {
        val action = if (RingPlan.isCardKey(key)) AlarmReceiver.ACTION_COUNTDOWN else AlarmReceiver.ACTION_RING
        broadcast(key, action, null, PendingIntent.FLAG_NO_CREATE)?.let {
            alarmManager.cancel(it)
            it.cancel()
        }
    }

    private fun broadcast(key: String, action: String, info: RingInfo?, flags: Int): PendingIntent? {
        val intent = Intent(context, AlarmReceiver::class.java)
            .setAction(action)
            .setData(Uri.Builder().scheme("calarm").authority("alarm").appendPath(key).build())
        info?.writeTo(intent)
        return PendingIntent.getBroadcast(context, 0, intent, flags or PendingIntent.FLAG_IMMUTABLE)
    }

    companion object {
        private const val KEY_SCHEDULED = "scheduledKeys"
        const val TEST_RING_SECONDS = 10L
    }
}
