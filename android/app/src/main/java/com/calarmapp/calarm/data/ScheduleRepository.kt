package com.calarmapp.calarm.data

import android.content.Context
import com.calarmapp.calarm.alarm.AlarmRingService
import com.calarmapp.calarm.alarm.AlarmScheduler
import com.calarmapp.calarm.core.ActivityLog
import com.calarmapp.calarm.core.AlarmJournal
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.AlarmPlanner
import com.calarmapp.calarm.core.EventContinuity
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.SoundPolicy
import com.calarmapp.calarm.core.SourcePolicy
import java.time.Instant

/** Calendar rows plus alarm settings, turned into a schedule and handed to the alarm scheduler. */
class ScheduleRepository(context: Context) {
    private val appContext = context.applicationContext
    val store = SharedPrefsStore(appContext)
    val preferences = SharedPrefsStore.preferences(appContext)
    val calendars = CalendarRepository(appContext)
    private val scheduler = AlarmScheduler(appContext)

    data class Snapshot(
        val events: List<ScheduleEvent>,
        val plan: AlarmPlanner.Plan,
        val scheduled: Int,
        val failures: List<String>,
        val missed: List<AlarmJournal.Missed>,
    )

    fun load(now: Instant = Instant.now()): List<ScheduleEvent> {
        val raw = calendars.upcoming(now, AlarmOffset.recommendedFetchDays, preferences.disabledCalendarIds)
        val events = raw.map {
            ScheduleEvent(
                id = it.occurrenceId,
                title = it.title,
                start = it.start,
                end = it.end,
                location = it.location,
                calendarId = it.calendarId,
                calendarTitle = it.calendarTitle,
                calendarColor = it.calendarColor,
                alarmOffsets = preferences.effectiveAlarmOffsets(it.occurrenceId, it.isDeclined),
                isDeclined = it.isDeclined,
            )
        }
        return SourcePolicy.hidingBusyTwins(SourcePolicy.dedupe(events))
    }

    /** Reloads and re-arms every alarm. Safe to call from anywhere, any number of times. */
    fun sync(now: Instant = Instant.now()): Snapshot = synchronized(LOCK) { syncLocked(now) }

    private fun syncLocked(now: Instant): Snapshot {
        val previous = preferences.lastSyncedOccurrences
        val events = carrySettingsAcrossIdChanges(previous, load(now), now)
        if (calendars.hasPermission()) preferences.lastSyncedOccurrences = events.map(EventContinuity.Occurrence::of)
        if (previous.size != events.size) ActivityLog.record(store, ActivityLog.Kind.SYNC, "${events.size} events", now)

        val plan = AlarmPlanner.plan(events, now, preferences.pausedUntil)
        val result = scheduler.replaceAll(plan.groups, preferences.countdownLead, now)
        if (result.changed) {
            val sound = SoundPolicy.label(preferences.vibrateInsteadOfRinging, preferences.vibrateDuringDnd, AlarmRingService.isDoNotDisturbOn(appContext))
            val next = plan.groups.minByOrNull { it.fireTime }?.let { " · next ${java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date(it.fireTime.toEpochMilli()))}" }.orEmpty()
            ActivityLog.record(store, ActivityLog.Kind.RESCHED, "${result.scheduled} alarms · $sound$next", now)
        }
        result.failures.forEach { ActivityLog.record(store, ActivityLog.Kind.FAIL, it, now) }

        val keep = events.map { it.id }.toSet()
        preferences.pruneOverrides { id -> id.rawValue in keep || id.start.isAfter(now) }
        return Snapshot(events, plan, result.scheduled, result.failures, AlarmJournal.missed(AlarmJournal.load(store), now))
    }

    /**
     * A moved or re-created meeting arrives under a new occurrence ID. Hands the old ID's armed
     * setting to it (iOS `carrySettingsAcrossIDChanges`), so it does not fall back to "No alarm".
     */
    private fun carrySettingsAcrossIdChanges(previous: List<EventContinuity.Occurrence>, current: List<ScheduleEvent>, now: Instant): List<ScheduleEvent> {
        val currentIds = current.map { it.id }.toSet()
        val removed = previous.filter {
            it.id !in currentIds && preferences.hasOverride(it.id) && preferences.alarmOffsets(it.id).isNotEmpty()
        }
        if (removed.isEmpty()) return current
        val previousIds = previous.map { it.id }.toSet()
        val unconfigured = current.filter { !preferences.hasOverride(it.id) }.map(EventContinuity.Occurrence::of)
        val moves = EventContinuity.carriedSettings(removed, unconfigured.filter { it.id !in previousIds }, unconfigured, now)
        if (moves.isEmpty()) return current
        preferences.moveOverrides(moves)
        val targets = moves.values.toSet()
        ActivityLog.record(store, ActivityLog.Kind.SYNC, "kept settings of ${moves.size} moved event${if (moves.size == 1) "" else "s"}", now)
        return current.map { if (it.id in targets) it.copy(alarmOffsets = preferences.effectiveAlarmOffsets(it.id, it.isDeclined)) else it }
    }

    private companion object {
        /** The app and the background worker each hold a repository; one sync at a time between them. */
        val LOCK = Any()
    }
}
