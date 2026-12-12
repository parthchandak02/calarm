package com.calarmapp.calarm.core

import kotlinx.serialization.Serializable
import java.time.Instant

/**
 * Port of iOS `AlarmChangeSummary`: what a calendar sync did to alarms the user had armed. A
 * meeting moved or deleted in the calendar moves or drops its alarm without a word, and a silent
 * change is how a meeting gets missed.
 */
object AlarmChangeSummary {
    enum class Kind { EVENT, TEST, SNOOZE }

    @Serializable
    data class Ring(val occurrenceId: String, val title: String, val ringEpochSeconds: Long, val kind: Kind = Kind.EVENT) {
        val ringTime: Instant get() = Instant.ofEpochSecond(ringEpochSeconds)
    }

    sealed interface Change {
        data class Moved(val title: String, val from: Instant, val to: Instant) : Change
        data class Removed(val title: String, val was: Instant) : Change
    }

    data class Notice(val title: String, val lines: List<String>)

    /** Calendar clocks differ by fractions of a second between sources. */
    const val MINIMUM_SHIFT_SECONDS = 60L

    /**
     * [previous]: the rings last scheduled; [current]: the rings after this sync; [moved]:
     * [EventContinuity.carriedSettings], old occurrence ID → new.
     *
     * Each meeting is compared by its next ring only, so one with two alarms that moved is one
     * change. A meeting whose ID changed with no armed setting to carry (armed by the default) is
     * matched by title within a day among occurrences that were not there before; otherwise it
     * would read "removed" while it still rings.
     */
    fun changes(previous: List<Ring>, current: List<Ring>, moved: Map<String, String>, now: Instant): List<Change> {
        val previousNext = nextRings(previous, now)
        val currentNext = nextRings(current, now)
        val previousIds = previous.map { it.occurrenceId }.toSet()
        val currentIds = current.filter { it.kind == Kind.EVENT }.map { it.occurrenceId }.toSet()
        val taken = mutableSetOf<String>()
        val result = mutableListOf<Change>()

        for (old in previousNext.values.sortedBy { it.ringEpochSeconds }) {
            val distance = { r: Ring -> Math.abs(r.ringEpochSeconds - old.ringEpochSeconds) }
            val carried = moved[old.occurrenceId]
            val target = when {
                old.occurrenceId in currentIds -> old.occurrenceId
                carried != null && carried in currentIds && carried !in taken -> carried
                else -> currentNext.values.filter {
                    it.occurrenceId !in previousIds && it.occurrenceId !in taken &&
                        it.title == old.title && distance(it) <= EventContinuity.maximumMove.seconds
                }.minByOrNull(distance)?.occurrenceId
            }
            if (target != null) taken += target
            val new = target?.let { currentNext[it] }
            when {
                new == null -> result += Change.Removed(old.title, old.ringTime)
                distance(new) >= MINIMUM_SHIFT_SECONDS -> result += Change.Moved(old.title, old.ringTime, new.ringTime)
            }
        }
        return result
    }

    /** "Standup moved: now rings 10:25 (was 9:55)" / "Standup removed: it will not ring". */
    fun line(change: Change, time: (Instant) -> String): String = when (change) {
        is Change.Moved -> "${change.title} moved: now rings ${time(change.to)} (was ${time(change.from)})"
        is Change.Removed -> "${change.title} removed: it will not ring"
    }

    /** One change is the whole notification; several are counted, one line each. */
    fun notice(changes: List<Change>, time: (Instant) -> String): Notice? = when (changes.size) {
        0 -> null
        1 -> Notice(line(changes[0], time), emptyList())
        else -> Notice("${changes.size} alarms changed", changes.map { line(it, time) })
    }

    /** Snoozes and test alarms are the user's own doing, and a ring already past is history. */
    private fun nextRings(rings: List<Ring>, now: Instant): Map<String, Ring> =
        rings.filter { it.kind == Kind.EVENT && it.ringTime.isAfter(now) }
            .groupBy { it.occurrenceId }
            .mapValues { (_, group) -> group.minBy { it.ringEpochSeconds } }
}
