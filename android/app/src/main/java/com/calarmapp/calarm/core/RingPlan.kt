package com.calarmapp.calarm.core

import java.time.Instant

/**
 * What `AlarmScheduler.replaceAll` hands the OS, worked out without touching it: the rings and
 * countdown cards to set, the card to show right now, and which keys from the last plan to cancel.
 * A key left out of `toCancel` that is no longer wanted would ring for a deleted meeting, except
 * the rings in flight (`AlarmPlanner.Plan.inFlight`): those are kept, and stay in the ledger.
 */
object RingPlan {
    const val CARD_PREFIX = "card|"

    data class Card(val key: String, val group: AlarmGrouping.Group, val start: Instant)

    data class Result(
        val rings: Map<String, AlarmGrouping.Group>,
        val futureCards: List<Card>,
        val showNow: Card?,
        val toCancel: Set<String>,
        val wanted: Set<String>,
        /** In flight and already with the OS. */
        val held: Set<String> = emptySet(),
    )

    /** iOS `RemovedAlarmPolicy.suspiciousEmptyCount`: one meeting may go, several at once is a bad read. */
    private const val SUSPICIOUS_EMPTY_COUNT = 2

    /** A sync returned nothing although several meetings from the last one are still ahead. */
    fun isSuspiciousEmpty(loaded: Int, previous: List<EventContinuity.Occurrence>, now: Instant): Boolean =
        loaded == 0 && previous.count { it.start.isAfter(now) } >= SUSPICIOUS_EMPTY_COUNT

    fun isCardKey(key: String): Boolean = key.startsWith(CARD_PREFIX)

    fun of(groups: List<AlarmGrouping.Group>, lead: CountdownLead, previous: Set<String>, now: Instant, inFlight: Set<String> = emptySet()): Result {
        val sorted = groups.sortedBy { it.fireTime }
        val rings = sorted.associateBy { it.primary.key }
        val starts = CountdownWindow.starts(sorted.map { it.fireTime }, lead, now)
        val cards = sorted.zip(starts).mapNotNull { (group, start) -> start?.let { Card(CARD_PREFIX + group.primary.key, group, it) } }
        val wanted = rings.keys + cards.map { it.key }
        val held = previous intersect inFlight
        return Result(
            rings = rings,
            futureCards = cards.filter { it.start.isAfter(now) },
            showNow = cards.filter { !it.start.isAfter(now) }.minByOrNull { it.group.fireTime },
            toCancel = previous - wanted - held,
            wanted = wanted + held,
            held = held,
        )
    }
}
