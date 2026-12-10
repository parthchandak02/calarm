package com.calarmapp.calarm.core

import java.time.Instant

/**
 * Which calendar-provider rows become schedule events. Only all-day, cancelled, ended and
 * switched-off-calendar rows are dropped; a declined meeting is kept (it shows, marked declined),
 * because a missed meeting is the worst outcome and every other filter fails open.
 */
object CalendarRows {
    const val UNTITLED = "(No title)"

    fun include(isAllDay: Boolean, isCancelled: Boolean, calendarId: String, disabledCalendarIds: Set<String>, end: Instant, now: Instant): Boolean =
        !isAllDay && !isCancelled && calendarId !in disabledCalendarIds && end.isAfter(now)

    fun title(raw: String?): String = raw?.takeIf { it.isNotBlank() } ?: UNTITLED

    fun location(raw: String?): String? = raw?.takeIf { it.isNotBlank() }
}
