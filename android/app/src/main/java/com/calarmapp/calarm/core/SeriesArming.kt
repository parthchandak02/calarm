package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/**
 * The user's "every occurrence" choice for a repeating meeting, keyed by its series ID.
 * [lastSeen] is Unix seconds: when a sync last returned any occurrence of the series. The same
 * shape, under the same storage key, as iOS `SeriesOverride`.
 */
@Serializable
data class SeriesOverride(val alarmOffsets: List<String>, val lastSeen: Long)

/**
 * Port of iOS `SeriesArming`: "arm every occurrence" of a repeating meeting. An occurrence
 * rings its own choice first (an explicit "no alarm" skips just that one), then its series',
 * then smart arming and the default. [DeclinedEventPolicy] runs after this: arming a series
 * is not arming each declined occurrence by hand.
 */
object SeriesArming {
    /**
     * How long a series keeps its choice after its last occurrence left the sync window. Over a
     * year, because the window is about a week: with 30 days a quarterly or yearly meeting lost
     * its choice every time.
     */
    val retention: Duration = Duration.ofDays(400)

    enum class Source { OCCURRENCE, SERIES, FALLBACK }

    fun source(hasOwnChoice: Boolean, seriesArmed: Boolean): Source = when {
        hasOwnChoice -> Source.OCCURRENCE
        seriesArmed -> Source.SERIES
        else -> Source.FALLBACK
    }

    /** [own]: null when the occurrence has no choice of its own. [series]: null when not armed. */
    fun <T> offsets(own: List<T>?, series: List<T>?, fallback: List<T>): List<T> =
        when (source(own != null, !series.isNullOrEmpty())) {
            Source.OCCURRENCE -> own.orEmpty()
            Source.SERIES -> series.orEmpty()
            Source.FALLBACK -> fallback
        }

    /** Turned off for this one occurrence while the rest of its series rings. */
    fun <T> isSkipped(own: List<T>?, series: List<T>?): Boolean =
        own != null && !series.isNullOrEmpty() && own.isEmpty()

    /**
     * The provider gives a recurring event one row whose instances share its `EVENT_ID`; a
     * changed instance is an exception row of its own whose `ORIGINAL_ID` names the series.
     * Event IDs are unique across calendars; the calendar is in the ID for readability.
     */
    fun androidSeriesId(calendarId: String, eventId: Long, hasRule: Boolean, originalId: String?): String? = when {
        hasRule -> "android:$calendarId:$eventId"
        !originalId.isNullOrEmpty() -> "android:$calendarId:$originalId"
        else -> null
    }

    /** Marks each series in [seen] as seen [now] and drops those unseen for longer than [retention]. */
    fun refreshed(stored: Map<String, SeriesOverride>, seen: Set<String>, now: Instant): Map<String, SeriesOverride> {
        val nowSeconds = now.epochSecond
        return stored.mapNotNull { (id, entry) ->
            when {
                id in seen -> id to entry.copy(lastSeen = maxOf(entry.lastSeen, nowSeconds))
                nowSeconds - entry.lastSeen <= retention.seconds -> id to entry
                else -> null
            }
        }.toMap()
    }
}
