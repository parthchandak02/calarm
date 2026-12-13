package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.format.TextStyle
import java.util.Locale

/**
 * What the Next alarm widget shows (iOS `NextAlarmSnapshot`). Written after every sync from the
 * rings actually handed to the OS, so a ring withheld by a pause is already left out.
 */
@Serializable
data class NextAlarmSnapshot(
    val version: Int = SCHEMA_VERSION,
    /** Upcoming rings, soonest first, at most [MAX_RINGS]. */
    val rings: List<Ring>,
    /** More rings existed than were kept: running out means "open the app", not "nothing armed". */
    val truncated: Boolean = false,
    val pausedUntilMillis: Long? = null,
) {
    @Serializable
    data class Ring(val eventId: String, val title: String, val fireMillis: Long) {
        val fireTime: Instant get() = Instant.ofEpochMilli(fireMillis)
    }

    sealed interface Board {
        data class Next(val ring: Ring, val following: List<Ring>) : Board
        data class Paused(val until: Instant) : Board
        data object Idle : Board
        /** No snapshot, or every kept ring has passed and more existed: the app has to run. */
        data object Stale : Board
    }

    /** The same rule as [DepartureBoard.board]: a running pause wins over a ring. */
    fun board(now: Instant): Board {
        pausedUntilMillis?.let { Instant.ofEpochMilli(it) }?.takeIf { now.isBefore(it) }?.let { return Board.Paused(it) }
        val upcoming = rings.filter { it.fireTime.isAfter(now) }
        val next = upcoming.firstOrNull() ?: return if (truncated) Board.Stale else Board.Idle
        return Board.Next(next, upcoming.drop(1).take(2))
    }

    companion object {
        const val SCHEMA_VERSION = 1
        /** The widget shows three, but keeps more so it can move on at each ring without a sync. */
        const val MAX_RINGS = 16
        const val IDLE_LABEL = "NO ALARMS ARMED"
        const val STALE_LABEL = "OPEN CALARM"

        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

        fun of(rings: List<Ring>, pausedUntil: Instant?, now: Instant): NextAlarmSnapshot {
            val upcoming = rings.filter { it.fireTime.isAfter(now) }.sortedBy { it.fireMillis }
            return NextAlarmSnapshot(
                rings = upcoming.take(MAX_RINGS),
                truncated = upcoming.size > MAX_RINGS,
                pausedUntilMillis = pausedUntil?.takeIf { now.isBefore(it) }?.toEpochMilli(),
            )
        }

        /** One ring per group, as the OS rings it: a shared minute reads "Standup + 1 more". */
        fun fromPlan(groups: List<AlarmGrouping.Group>, pausedUntil: Instant?, now: Instant): NextAlarmSnapshot =
            of(groups.map { Ring(it.primary.occurrenceId, it.title, it.fireTime.toEpochMilli()) }, pausedUntil, now)

        fun encode(snapshot: NextAlarmSnapshot): String = json.encodeToString(serializer(), snapshot)

        /** Null for anything unreadable or from a newer schema, so an old widget never misreads it. */
        fun decode(text: String?): NextAlarmSnapshot? =
            text?.let { runCatching { json.decodeFromString(serializer(), it) }.getOrNull() }
                ?.takeIf { it.version <= SCHEMA_VERSION }

        /** "RINGS 8:50 AM" today, "RINGS TUE 8:50 AM" on another day. */
        fun ringLabel(fire: Instant, now: Instant, zone: ZoneId, locale: Locale = Locale.getDefault()): String {
            val date = fire.atZone(zone)
            val time = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(locale).format(date)
            val sameDay = date.toLocalDate() == now.atZone(zone).toLocalDate()
            val day = if (sameDay) "" else date.dayOfWeek.getDisplayName(TextStyle.SHORT, locale).trimEnd('.') + " "
            return "RINGS $day$time".uppercase(locale)
        }

        /** "PAUSED UNTIL MON 15 DEC". */
        fun pausedLabel(until: Instant, zone: ZoneId, locale: Locale = Locale.getDefault()): String =
            "PAUSED UNTIL ${AlarmPause.dayText(until, zone, locale)}".uppercase(locale)
    }
}
