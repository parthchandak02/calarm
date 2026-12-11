package com.calarmapp.calarm.core

import java.time.Instant

/**
 * The offer made after the default alarm changes (iOS `DefaultAlarmChange`): events armed earlier
 * keep their own time, so a new default alone left meetings ringing at an old one.
 */
object DefaultAlarmChange {
    data class Offer(val offset: AlarmOffset, val eventCount: Int)

    /** Upcoming armed events whose alarms are not already just [offset]. Nothing for "No alarm": the offer only changes when an event rings, never whether it does. */
    fun eventIdsToAlign(events: List<ScheduleEvent>, offset: AlarmOffset, now: Instant): Set<String> {
        if (!offset.isSchedulable) return emptySet()
        return events.filter { it.alarmEnabled && it.isUpcoming(now) && it.alarmOffsets != listOf(offset) }.map { it.id }.toSet()
    }

    fun offer(events: List<ScheduleEvent>, offset: AlarmOffset, now: Instant): Offer? =
        eventIdsToAlign(events, offset, now).size.takeIf { it > 0 }?.let { Offer(offset, it) }
}
