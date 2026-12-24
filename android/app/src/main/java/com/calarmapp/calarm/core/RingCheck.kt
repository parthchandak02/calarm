package com.calarmapp.calarm.core

import java.time.Duration
import java.time.Instant

/**
 * The last look at the calendar before a calendar ring sounds. Sync can lag a change made on
 * the web (Doze defers the job, the sync adapter has not delivered it yet), and the old alarm
 * then rang for a meeting that moved or no longer exists. iOS cannot do this: AlarmKit runs
 * no app code before it rings.
 *
 * Fails open: the ring is held back only on positive evidence that every meeting in it is
 * gone. A failed query, a missing permission, a locked phone or anything unexpected rings.
 */
object RingCheck {
    /** What the calendar provider says about one occurrence. */
    enum class Lookup { STILL_ON, GONE, UNKNOWN }

    /** A meeting whose start moved by less than this is the same ring. */
    val tolerance: Duration = Duration.ofSeconds(60)

    /** Instances of the occurrence's event around its start: begin time and whether cancelled. */
    data class Row(val begin: Instant, val cancelled: Boolean)

    /**
     * Whether a calendar row can stand for the occurrence. Its own event, unless that was
     * [deleted]; a changed occurrence of the same series, which gets a row of its own; or the
     * same title, for an event another tool or account re-created. Without the last two, an
     * edited location was enough to call a meeting gone and keep its alarm silent.
     */
    fun matches(eventId: String, title: String?, deleted: Boolean, rowEventId: String, rowOriginalId: String?, rowTitle: String?): Boolean =
        (rowEventId == eventId && !deleted) || rowOriginalId == eventId ||
            (!title.isNullOrBlank() && title.trim().equals(rowTitle?.trim(), ignoreCase = true))

    /**
     * [rows]: null when the query failed. An occurrence is still on when an uncancelled
     * instance of its event starts within [tolerance] of the start it was armed for.
     */
    fun lookup(occurrenceId: String, rows: List<Row>?): Lookup {
        val id = OccurrenceId.parse(occurrenceId) ?: return Lookup.UNKNOWN
        rows ?: return Lookup.UNKNOWN
        val stillOn = rows.any { !it.cancelled && Duration.between(it.begin, id.start).abs() < tolerance }
        return if (stillOn) Lookup.STILL_ON else Lookup.GONE
    }

    /** True only when the ring is from the calendar plan and every member is gone. */
    fun shouldSkip(key: String, lookups: List<Lookup>): Boolean =
        ReRing.isCalendarRing(key) && lookups.isNotEmpty() && lookups.all { it == Lookup.GONE }
}
