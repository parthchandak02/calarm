package com.calarmapp.calarm.core

import java.time.Instant

data class ScheduledAlarm(val offset: AlarmOffset, val fireTime: Instant)

data class ScheduleEvent(
    val id: String,
    val title: String,
    val start: Instant,
    val end: Instant,
    val location: String? = null,
    val calendarId: String,
    val calendarTitle: String,
    val calendarColor: Int? = null,
    val alarmOffsets: List<AlarmOffset> = emptyList(),
    val isDeclined: Boolean = false,
    val isBusyOnly: Boolean = false,
    /** Attendees, organiser, RSVP and repetition, for smart arming only. */
    val facts: MeetingFacts = MeetingFacts(),
    /** Why smart arming armed it, while that alarm still stands. */
    val smartReason: String? = null,
    /** When it did, in Unix time. */
    val smartDecidedAt: Long? = null,
    /** Names the series when the event repeats ([SeriesArming]), null for a one-off. */
    val seriesId: String? = null,
    /** Every occurrence of the series is armed. */
    val seriesArmed: Boolean = false,
    /** Turned off for this occurrence while its series is armed. */
    val skippedInSeries: Boolean = false,
) {
    val alarmEnabled: Boolean get() = alarmOffsets.isNotEmpty()

    fun scheduledAlarms(now: Instant): List<ScheduledAlarm> =
        alarmOffsets
            .map { ScheduledAlarm(it, it.fireTime(start)) }
            .filter { it.fireTime.isAfter(now) }
            .sortedBy { it.fireTime }

    fun isUpcoming(now: Instant): Boolean = start.isAfter(now)

    /** Null once every alarm has rung, even before the event starts: the start is not a ring. */
    fun nextAlarm(now: Instant): Instant? = scheduledAlarms(now).firstOrNull()?.fireTime

    fun isAlarmInPast(now: Instant): Boolean = alarmEnabled && !isUpcoming(now) && scheduledAlarms(now).isEmpty()

    fun isReminderPassed(now: Instant): Boolean = alarmEnabled && isUpcoming(now) && scheduledAlarms(now).isEmpty()
}
