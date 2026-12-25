package com.calarmapp.calarm.data

import android.content.Context
import com.calarmapp.calarm.alarm.AlarmChangeNotifications
import com.calarmapp.calarm.alarm.AlarmRingService
import com.calarmapp.calarm.alarm.AlarmScheduler
import com.calarmapp.calarm.core.ActivityLog
import com.calarmapp.calarm.core.AlarmChangeSummary
import com.calarmapp.calarm.core.AlarmJournal
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.AlarmPlanner
import com.calarmapp.calarm.core.EventContinuity
import com.calarmapp.calarm.core.NextAlarmSnapshot
import com.calarmapp.calarm.core.RingPlan
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.SoundPolicy
import com.calarmapp.calarm.core.SmartArming
import com.calarmapp.calarm.core.SmartArmingInput
import com.calarmapp.calarm.core.SourcePolicy
import com.calarmapp.calarm.widget.NextAlarmWidgets
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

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

    /** Null when the calendar could not be read. */
    fun load(now: Instant = Instant.now()): List<ScheduleEvent>? {
        val raw = calendars.upcoming(now, AlarmOffset.recommendedFetchDays, preferences.disabledCalendarIds) ?: return null
        val read = raw.map {
            ScheduleEvent(
                id = it.occurrenceId,
                title = it.title,
                start = it.start,
                end = it.end,
                location = it.location,
                calendarId = it.calendarId,
                calendarTitle = it.calendarTitle,
                calendarColor = it.calendarColor,
                alarmOffsets = preferences.effectiveAlarmOffsets(it.occurrenceId, it.isDeclined, it.seriesId),
                isDeclined = it.isDeclined,
                isTitleHidden = it.isTitleHidden,
                facts = it.facts,
                smartMark = preferences.smartArmingMark(it.occurrenceId, it.isDeclined, it.seriesId),
                seriesId = it.seriesId,
                seriesArmed = preferences.seriesOffsets(it.seriesId) != null,
                skippedInSeries = preferences.isSkippedInSeries(it.occurrenceId, it.seriesId),
            )
        }
        val decisions = preferences.smartArmingDecisions
        val current = SmartArming.droppingStaleSkips(decisions, read.map(SmartArmingInput::of), SmartArming.rulesKey(preferences.smartArmingRules))
        val events = if (current == decisions) {
            read
        } else {
            preferences.smartArmingDecisions = current
            read.map {
                it.copy(
                    alarmOffsets = preferences.effectiveAlarmOffsets(it.id, it.isDeclined, it.seriesId),
                    smartMark = preferences.smartArmingMark(it.id, it.isDeclined, it.seriesId),
                )
            }
        }
        return SourcePolicy.hidingBusyTwins(SourcePolicy.dedupe(events))
    }

    /**
     * Reloads and re-arms every alarm. Safe to call from anywhere, any number of times.
     * [reportAlarmChanges] is false when the user caused the change (an alarm armed, a calendar
     * turned off), so only what the calendar did is reported.
     */
    fun sync(now: Instant = Instant.now(), reportAlarmChanges: Boolean = true): Snapshot =
        synchronized(LOCK) { syncLocked(now, reportAlarmChanges) }

    private fun syncLocked(now: Instant, reportAlarmChanges: Boolean): Snapshot {
        val previous = preferences.lastSyncedOccurrences
        val loaded = load(now)
        if (loaded == null || (reportAlarmChanges && RingPlan.isSuspiciousEmpty(loaded.size, previous, now))) {
            return keepingAlarms(now)
        }
        val (events, moves) = carrySettingsAcrossIdChanges(previous, loaded, now)
        preferences.recordSeenSeries(events.mapNotNull { it.seriesId }.toSet(), now)
        preferences.lastSyncedOccurrences = events.map(EventContinuity.Occurrence::of)
        val rings = rings(events)
        val baseline = preferences.alarmChangeBaseline
        if (reportAlarmChanges && baseline != null) {
            // Smart arming leaving one off is not the calendar removing it.
            val leftOff = events.filter { it.smartMark?.armed == false }.map { it.id }.toSet()
            reportChanges(AlarmChangeSummary.changes(baseline.filter { it.occurrenceId !in leftOff }, rings, moves, now), now)
        }
        preferences.alarmChangeBaseline = rings
        if (previous.size != events.size) ActivityLog.record(store, ActivityLog.Kind.SYNC, "${events.size} events", now)

        val plan = AlarmPlanner.plan(events, now, preferences.pausedUntil)
        val result = scheduler.replaceAll(plan.groups, preferences.countdownLead, now, plan.inFlight)
        if (result.changed) {
            val sound = SoundPolicy.label(preferences.vibrateInsteadOfRinging, preferences.vibrateDuringDnd, AlarmRingService.isDoNotDisturbOn(appContext))
            val next = plan.groups.minByOrNull { it.fireTime }?.let { " · next ${java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(java.util.Date(it.fireTime.toEpochMilli()))}" }.orEmpty()
            ActivityLog.record(store, ActivityLog.Kind.RESCHED, "${result.scheduled} alarms · $sound$next", now)
        }
        result.failures.forEach { ActivityLog.record(store, ActivityLog.Kind.FAIL, it, now) }
        NextAlarmWidgets.publish(appContext, NextAlarmSnapshot.fromPlan(plan.groups, preferences.pausedUntil, now))

        val keep = events.map { it.id }.toSet()
        preferences.pruneOverrides { id -> id.rawValue in keep || id.start.isAfter(now) }
        val decisions = preferences.smartArmingDecisions
        if (decisions.keys.any { it !in keep }) preferences.smartArmingDecisions = decisions.filterKeys { it in keep }
        return Snapshot(events, plan, result.scheduled, result.failures, AlarmJournal.missed(AlarmJournal.load(store), now))
    }

    /**
     * The calendar could not be read, or read as empty when it held several meetings: every alarm
     * stays set and nothing remembered is overwritten, as iOS `RemovedAlarmPolicy` does. An alarm
     * for a meeting that really went is caught by `RingCheck` before it sounds.
     */
    private fun keepingAlarms(now: Instant): Snapshot {
        val hasPermission = calendars.hasPermission()
        // A fresh install has no permission and nothing to keep: not worth a line per sync.
        if (hasPermission || preferences.lastSyncedOccurrences.isNotEmpty()) {
            ActivityLog.record(store, ActivityLog.Kind.FAIL, "calendar not read, alarms kept", now)
        }
        val failures = if (hasPermission) listOf("Calendar could not be read. Alarms already set are kept.") else emptyList()
        return Snapshot(emptyList(), AlarmPlanner.Plan(emptyList(), emptyList()), 0, failures, AlarmJournal.missed(AlarmJournal.load(store), now))
    }

    /**
     * A moved or re-created meeting arrives under a new occurrence ID. Hands the old ID's armed
     * setting to it (iOS `carrySettingsAcrossIDChanges`), so it does not fall back to "No alarm".
     */
    private fun carrySettingsAcrossIdChanges(
        previous: List<EventContinuity.Occurrence>,
        current: List<ScheduleEvent>,
        now: Instant,
    ): Pair<List<ScheduleEvent>, Map<String, String>> {
        val currentIds = current.map { it.id }.toSet()
        val removed = previous.filter {
            // Own settings only: a series' alarm reaches the moved occurrence through its series ID.
            it.id !in currentIds && preferences.hasOverride(it.id) && preferences.alarmOffsets(it.id).isNotEmpty()
        }
        if (removed.isEmpty()) return current to emptyMap()
        val previousIds = previous.map { it.id }.toSet()
        val unconfigured = current.filter { !preferences.hasOverride(it.id) }.map(EventContinuity.Occurrence::of)
        val moves = EventContinuity.carriedSettings(removed, unconfigured.filter { it.id !in previousIds }, unconfigured, now)
        if (moves.isEmpty()) return current to emptyMap()
        preferences.moveOverrides(moves)
        val targets = moves.values.toSet()
        ActivityLog.record(store, ActivityLog.Kind.SYNC, "kept settings of ${moves.size} moved event${if (moves.size == 1) "" else "s"}", now)
        return current.map {
            if (it.id in targets) {
                it.copy(
                    alarmOffsets = preferences.effectiveAlarmOffsets(it.id, it.isDeclined, it.seriesId),
                    skippedInSeries = preferences.isSkippedInSeries(it.id, it.seriesId),
                    smartMark = preferences.smartArmingMark(it.id, it.isDeclined, it.seriesId),
                )
            } else {
                it
            }
        } to moves
    }

    private fun rings(events: List<ScheduleEvent>): List<AlarmChangeSummary.Ring> =
        events.flatMap { event ->
            event.alarmOffsets.map { AlarmChangeSummary.Ring(event.id, event.title, it.fireTime(event.start).epochSecond) }
        }

    /** Every change goes to the activity log; the notification follows Settings → Alarms. */
    private fun reportChanges(changes: List<AlarmChangeSummary.Change>, now: Instant) {
        if (changes.isEmpty()) return
        val zone = ZoneId.systemDefault()
        val time = { instant: Instant -> timeString(instant, now, zone) }
        changes.forEach { ActivityLog.record(store, ActivityLog.Kind.SYNC, AlarmChangeSummary.line(it, time), now) }
        if (!preferences.notifyAlarmChanges) return
        AlarmChangeSummary.notice(changes, time)?.let { AlarmChangeNotifications.show(appContext, it) }
    }

    private fun timeString(instant: Instant, now: Instant, zone: ZoneId): String {
        val date = instant.atZone(zone)
        val clock = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).format(date)
        return if (date.toLocalDate() == now.atZone(zone).toLocalDate()) clock else "${DateTimeFormatter.ofPattern("EEE").format(date)} $clock"
    }

    private companion object {
        /** The app and the background worker each hold a repository; one sync at a time between them. */
        val LOCK = Any()
    }
}
