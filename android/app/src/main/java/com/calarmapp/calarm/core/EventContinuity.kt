package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

/**
 * Port of iOS `EventContinuity`. Occurrence IDs embed the start time, so a moved meeting, or an
 * event re-created by another tool (Focus Block Creator inserts then removes), arrives under a
 * new ID. Its alarm setting stayed on the old ID and the new one fell back to the default,
 * usually "No alarm": an armed meeting went silent.
 */
object EventContinuity {
    @Serializable
    data class Occurrence(
        val id: String,
        val title: String,
        val startEpochSeconds: Long,
        val endEpochSeconds: Long,
        /** Null for an event that does not repeat, and in lists saved before 1.0.6. */
        val seriesId: String? = null,
    ) {
        val start: Instant get() = Instant.ofEpochSecond(startEpochSeconds)
        val end: Instant get() = Instant.ofEpochSecond(endEpochSeconds)
        val baseIdentifier: String? get() = OccurrenceId.parse(id)?.eventId

        companion object {
            fun of(event: ScheduleEvent) = Occurrence(event.id, event.title, event.start.epochSecond, event.end.epochSecond, event.seriesId)
        }
    }

    /**
     * How far a meeting may move and still be matched by its underlying event. Every occurrence
     * of a recurring series shares one event ID, so an unbounded match handed a deleted
     * occurrence's setting to one a week away. An event that does not repeat has an ID of its
     * own, so it may move any distance.
     */
    val maximumMove: Duration = Duration.ofHours(24)

    /**
     * Old ID → new ID for each removed occurrence that reappeared. Only armed settings travel
     * ([removed] holds armed occurrences only): a wrong carry then adds a ring, never silences a
     * meeting. Same underlying event first (or same series: Android gives a changed occurrence a
     * row, and so an event ID, of its own), nearest start within [maximumMove]; else the same
     * title in the same minute. An occurrence that has already ended left because it is over.
     */
    fun carriedSettings(
        removed: List<Occurrence>,
        added: List<Occurrence>,
        unconfigured: List<Occurrence>,
        now: Instant,
    ): Map<String, String> {
        val taken = mutableSetOf<String>()
        val result = linkedMapOf<String, String>()
        val addedIds = added.map { it.id }.toSet()
        for (old in removed) {
            if (!old.end.isAfter(now)) continue
            val distance = { o: Occurrence -> Math.abs(o.startEpochSeconds - old.startEpochSeconds) }
            val sameEvent = unconfigured.filter {
                val sameId = it.baseIdentifier != null && it.baseIdentifier == old.baseIdentifier
                val sameSeries = it.seriesId != null && it.seriesId == old.seriesId
                it.id in addedIds && it.id !in taken && (sameId || sameSeries) &&
                    (it.seriesId == null || distance(it) <= maximumMove.seconds)
            }
            val match = sameEvent.minByOrNull(distance)
                ?: unconfigured.firstOrNull { it.id !in taken && it.title == old.title && distance(it) < 60 }
                ?: continue
            result[old.id] = match.id
            taken += match.id
        }
        return result
    }
}
