package com.calarmapp.calarm.core

import java.time.Duration
import java.time.Instant
import kotlin.math.abs
import kotlin.math.ceil

/** Fixed alarm lead times, matching the iOS app's `AlarmOffsetOption` raw values. */
enum class AlarmOffset(val rawValue: String, val title: String, val shortLabel: String, val leadSeconds: Long) {
    NO_ALARM("noAlarm", "No alarm", "off", 0),
    AT_EVENT_TIME("atEventTime", "At event time", "at start", 0),
    ONE_MINUTE("oneMinute", "1 minute before", "−1m", 60),
    FIVE_MINUTES("fiveMinutes", "5 minutes before", "−5m", 5 * 60),
    TEN_MINUTES("tenMinutes", "10 minutes before", "−10m", 10 * 60),
    THIRTY_MINUTES("thirtyMinutes", "30 minutes before", "−30m", 30 * 60),
    SIXTY_MINUTES("sixtyMinutes", "60 minutes before", "−1h", 60 * 60),
    ONE_DAY_BEFORE("oneDayBefore", "1 day before (24 hours)", "−1d", 24 * 60 * 60);

    val isSchedulable: Boolean get() = this != NO_ALARM

    /** Used when the user arms an event while the default is "No alarm". */
    val enablingFallback: AlarmOffset get() = if (isSchedulable) this else TEN_MINUTES

    fun fireTime(eventStart: Instant): Instant = eventStart.minusSeconds(leadSeconds)

    companion object {
        val schedulable: List<AlarmOffset> = entries.filter { it.isSchedulable }
        val defaultPreferenceOptions: List<AlarmOffset> = entries.toList()

        fun fromRaw(raw: String): AlarmOffset? = entries.firstOrNull { it.rawValue == raw }

        fun nearest(minutes: Int): AlarmOffset =
            schedulable.minByOrNull { abs(it.leadSeconds / 60 - minutes) } ?: TEN_MINUTES

        val maxLead: Duration get() = Duration.ofSeconds(schedulable.maxOf { it.leadSeconds })

        val recommendedFetchDays: Int
            get() {
                val leadDays = ceil(maxLead.seconds / 86_400.0).toInt()
                return (leadDays + 7).coerceIn(7, 30)
            }
    }
}

enum class SnoozeDuration(val minutes: Int, val title: String) {
    ONE(1, "1 minute"),
    FIVE(5, "5 minutes"),
    TEN(10, "10 minutes"),
    FIFTEEN(15, "15 minutes"),
    THIRTY(30, "30 minutes");

    companion object {
        fun fromMinutes(minutes: Int): SnoozeDuration = entries.firstOrNull { it.minutes == minutes } ?: FIVE
    }
}
