package com.calarmapp.calarm.core

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.TextStyle
import java.util.Locale

/**
 * Settings → Alarms → Pause all alarms (iOS `AlarmPause`). While a pause runs, no calendar alarm
 * that would ring before it ends is handed to the OS; rings at or after the end are set as usual,
 * so the pause ends by itself even if CALarm is never opened again. Per-event arming is not
 * touched, so resuming restores every alarm. The test alarm and snoozes never pass through here.
 */
object AlarmPause {
    /** The end of the pause while it still runs, or null. A pause already over is no pause. */
    fun activeUntil(pausedUntil: Instant?, now: Instant): Instant? =
        pausedUntil?.takeIf { now.isBefore(it) }

    fun isPaused(pausedUntil: Instant?, now: Instant): Boolean = activeUntil(pausedUntil, now) != null

    fun withholds(fireTime: Instant, pausedUntil: Instant?, now: Instant): Boolean {
        val until = activeUntil(pausedUntil, now) ?: return false
        return fireTime.isBefore(until)
    }

    /** The pause ends at local midnight starting the day alarms resume. */
    fun end(resumeDay: LocalDate, zone: ZoneId): Instant = resumeDay.atStartOfDay(zone).toInstant()

    /** The first day a pause can resume on: tomorrow. Today's midnight has already passed. */
    fun earliestResumeDay(now: Instant, zone: ZoneId): LocalDate = now.atZone(zone).toLocalDate().plusDays(1)

    /** "Mon 15 Dec", as on iOS. */
    fun dayText(time: Instant, zone: ZoneId, locale: Locale = Locale.getDefault()): String {
        val day = time.atZone(zone).toLocalDate()
        return "${day.dayOfWeek.getDisplayName(TextStyle.SHORT, locale)} ${day.dayOfMonth} ${day.month.getDisplayName(TextStyle.SHORT, locale)}"
    }

    fun pausedLogText(until: Instant, zone: ZoneId, locale: Locale = Locale.getDefault()): String =
        "paused until ${dayText(until, zone, locale)}"

    const val RESUMED_LOG_TEXT = "resumed"
}
