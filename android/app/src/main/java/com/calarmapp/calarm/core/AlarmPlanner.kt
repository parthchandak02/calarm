package com.calarmapp.calarm.core

import java.time.Instant

/** Which rings to hand the OS, as a pure function of the schedule and the clock. */
object AlarmPlanner {
    /**
     * [inFlight] holds the keys of rings due within seconds either side of now. They are not set
     * again, but one the OS already holds must be left alone: a sync in the last two seconds
     * used to cancel it, and nothing rang.
     */
    data class Plan(val groups: List<AlarmGrouping.Group>, val tooSoon: List<AlarmGrouping.Member>, val inFlight: Set<String> = emptySet())

    /** A ring under this far away is skipped: the OS cannot be trusted to deliver it on time. */
    const val MIN_LEAD_SECONDS = 2L

    /** How long past its time a ring may still be on its way from the OS. */
    const val DELIVERY_GRACE_SECONDS = 60L

    /** A ring inside a pause is left out, neither set nor reported too soon. */
    fun plan(events: List<ScheduleEvent>, now: Instant, pausedUntil: Instant? = null): Plan {
        val rings = events.flatMap { event ->
            event.alarmOffsets.map { offset ->
                AlarmGrouping.Member(event.id, offset, offset.fireTime(event.start), event.title, event.start, event.isBusyOnly, event.calendarColor)
            }
        }.filter { !AlarmPause.withholds(it.fireTime, pausedUntil, now) }
        val members = rings.filter { it.fireTime.isAfter(now) }
        val (tooSoon, schedulable) = members.partition { it.fireTime.epochSecond - now.epochSecond < MIN_LEAD_SECONDS }
        val overdue = rings.filter { !it.fireTime.isAfter(now) && it.fireTime.isAfter(now.minusSeconds(DELIVERY_GRACE_SECONDS)) }
        return Plan(AlarmGrouping.groups(schedulable), tooSoon, (tooSoon + overdue).map { it.key }.toSet())
    }
}
