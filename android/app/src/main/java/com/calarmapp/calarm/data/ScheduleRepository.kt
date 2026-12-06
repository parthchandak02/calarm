package com.calarmapp.calarm.data

import android.content.Context
import com.calarmapp.calarm.alarm.AlarmScheduler
import com.calarmapp.calarm.core.AlarmOffset
import com.calarmapp.calarm.core.AlarmPlanner
import com.calarmapp.calarm.core.ScheduleEvent
import com.calarmapp.calarm.core.SourcePolicy
import java.time.Instant

/** Calendar rows plus alarm settings, turned into a schedule and handed to the alarm scheduler. */
class ScheduleRepository(context: Context) {
    private val appContext = context.applicationContext
    val preferences = SharedPrefsStore.preferences(appContext)
    val calendars = CalendarRepository(appContext)
    private val scheduler = AlarmScheduler(appContext)

    data class Snapshot(val events: List<ScheduleEvent>, val plan: AlarmPlanner.Plan, val scheduled: Int)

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
    fun sync(now: Instant = Instant.now()): Snapshot {
        val events = load(now)
        val plan = AlarmPlanner.plan(events, now)
        val scheduled = scheduler.replaceAll(plan.groups, preferences.countdownLead, now)
        val keep = events.map { it.id }.toSet()
        preferences.pruneOverrides { id -> id.rawValue in keep || id.start.isAfter(now) }
        return Snapshot(events, plan, scheduled)
    }
}
