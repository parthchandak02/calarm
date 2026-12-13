package com.calarmapp.calarm.core

import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Locale

/** Text for the schedule's departure-board layout. */
object DepartureBoard {
    val countdownUnits = listOf("DAYS", "HRS", "MIN", "SEC")

    data class Ring(val eventId: String, val title: String, val fireTime: Instant)

    fun nextRing(rings: List<Ring>, now: Instant): Ring? =
        rings.filter { it.fireTime.isAfter(now) }.minByOrNull { it.fireTime }

    /** What the next-alarm board shows: a countdown, a running pause, or nothing armed. */
    sealed interface Board {
        data class Next(val ring: Ring) : Board
        data class Paused(val until: Instant) : Board
        data object Idle : Board
    }

    /** While alarms are paused the board says so instead of counting to a ring that will not sound. */
    fun board(rings: List<Ring>, pausedUntil: Instant?, now: Instant): Board {
        AlarmPause.activeUntil(pausedUntil, now)?.let { return Board.Paused(it) }
        return nextRing(rings, now)?.let(Board::Next) ?: Board.Idle
    }

    const val PAUSED_TITLE = "ALARMS PAUSED"

    fun pausedDetail(until: Instant, zone: ZoneId, locale: Locale = Locale.getDefault()): String =
        "Alarms ring again from ${AlarmPause.dayText(until, zone, locale)}."

    /** `DD HH MM SS`, each two digits. Days cap at 99. */
    fun countdownGroups(until: Instant, now: Instant): List<String> {
        val seconds = Duration.between(now, until).seconds.coerceAtLeast(0)
        val days = (seconds / 86_400).coerceAtMost(99)
        return listOf(days, seconds % 86_400 / 3_600, seconds % 3_600 / 60, seconds % 60)
            .map { it.toString().padStart(2, '0') }
    }

    fun rowLabel(event: ScheduleEvent, now: Instant, tooSoon: Boolean = false, missed: Boolean = false): String = when {
        missed -> "missed"
        tooSoon -> "too soon"
        !event.alarmEnabled -> if (event.skippedInSeries) "skipped" else if (event.isDeclined) "declined" else "off"
        event.isAlarmInPast(now) -> "past"
        event.isReminderPassed(now) -> "passed"
        else -> event.scheduledAlarms(now).joinToString(" ") { it.offset.shortLabel }
    }

    data class DayParts(val relative: String?, val tiles: List<String>)

    fun dayParts(date: Instant, now: Instant, zone: ZoneId, locale: Locale = Locale.getDefault()): DayParts {
        val day = date.atZone(zone).toLocalDate()
        val today = now.atZone(zone).toLocalDate()
        val weekday = day.dayOfWeek.getDisplayName(TextStyle.SHORT, locale).uppercase(locale).trimEnd('.')
        val dayOfMonth = day.dayOfMonth.toString()
        return when (day) {
            today -> DayParts("TODAY", listOf(weekday, dayOfMonth))
            today.plusDays(1) -> DayParts("TOMORROW", listOf(weekday, dayOfMonth))
            else -> DayParts(
                null,
                listOf(weekday, dayOfMonth, day.month.getDisplayName(TextStyle.SHORT, locale).uppercase(locale).trimEnd('.')),
            )
        }
    }
}
