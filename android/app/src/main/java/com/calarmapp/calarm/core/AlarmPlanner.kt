package com.calarmapp.calarm.core

import java.time.Instant

/** Which rings to hand the OS, as a pure function of the schedule and the clock. */
object AlarmPlanner {
    data class Plan(val groups: List<AlarmGrouping.Group>, val tooSoon: List<AlarmGrouping.Member>)

    /** A ring under this far away is skipped: the OS cannot be trusted to deliver it on time. */
    const val MIN_LEAD_SECONDS = 2L

    /** A ring inside a pause is left out, neither set nor reported too soon. */
    fun plan(events: List<ScheduleEvent>, now: Instant, pausedUntil: Instant? = null): Plan {
        val members = events.flatMap { event ->
            event.alarmOffsets.map { offset ->
                AlarmGrouping.Member(event.id, offset, offset.fireTime(event.start), event.title, event.start, event.isBusyOnly, event.calendarColor)
            }
        }.filter { it.fireTime.isAfter(now) && !AlarmPause.withholds(it.fireTime, pausedUntil, now) }
        val (tooSoon, schedulable) = members.partition { it.fireTime.epochSecond - now.epochSecond < MIN_LEAD_SECONDS }
        return Plan(AlarmGrouping.groups(schedulable), tooSoon)
    }
}
