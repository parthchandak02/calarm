package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Test

class BootPlanTest {
    private fun ring(key: String = "e1_100|0", minutes: Long = 30, title: String = "Standup", eventId: String? = "e1_100", ids: List<String> = listOf("e1_100")) =
        BootPlan.Ring(key, title, NOW.plusSeconds((minutes + 10) * 60), NOW.plusSeconds(minutes * 60), eventId, ids)

    @Test fun roundTrips() {
        val rings = listOf(ring(), ring("e2_200|0", 90, "Design review", "e2_200", listOf("e2_200", "e3_200")))
        assertEquals(rings, BootPlan.decode(BootPlan.encode(rings)))
    }

    @Test fun escapesSeparatorsInTitlesAndIds() {
        val awkward = ring(title = "Tab\there\nnew line \\ back\\slash\r", eventId = "a\tb", ids = listOf("x\\t", "y\nz", ""))
        assertEquals(listOf(awkward), BootPlan.decode(BootPlan.encode(listOf(awkward))))
    }

    @Test fun missingEventIdAndOccurrencesRoundTrip() {
        val test = ring(key = "test|1", eventId = null, ids = emptyList())
        assertEquals(listOf(test), BootPlan.decode(BootPlan.encode(listOf(test))))
    }

    @Test fun emptyAndNullDecodeToNothing() {
        assertEquals(emptyList<BootPlan.Ring>(), BootPlan.decode(null))
        assertEquals(emptyList<BootPlan.Ring>(), BootPlan.decode(""))
        assertEquals(emptyList<BootPlan.Ring>(), BootPlan.decode(BootPlan.encode(emptyList())))
    }

    @Test fun damagedLinesAreSkippedAndTheRestKept() {
        val good = ring()
        val text = "garbage\nk\tt\tnot-a-number\t5\t\n" + BootPlan.encode(listOf(good))
        assertEquals(listOf(good), BootPlan.decode(text))
    }

    @Test fun upcomingDropsRingsAlreadyDue() {
        val past = ring("past", -5)
        val due = ring("due", 0)
        val future = ring("future", 5)
        assertEquals(listOf(future), BootPlan.upcoming(listOf(past, due, future), NOW))
    }

    @Test fun addingReplacesSameKeyAndPrunesPast() {
        val past = ring("past", -5)
        val kept = ring("kept", 20)
        val snooze = ring("snooze|1", 5)
        val result = BootPlan.adding(snooze, listOf(past, kept, ring("snooze|1", 50)), NOW)
        assertEquals(listOf(kept, snooze), result)
    }

    @Test fun replacingPlanKeepsUpcomingSnoozesAndTestsOnly() {
        val oldEvent = ring("e9_900|0", 15)
        val snooze = ring("${BootPlan.SNOOZE_PREFIX}1", 5)
        val oldSnooze = ring("${BootPlan.SNOOZE_PREFIX}0", -1)
        val test = ring("${BootPlan.TEST_PREFIX}2", 1)
        val planned = listOf(ring("e1_100|0", 30))
        assertEquals(listOf(snooze, test) + planned, BootPlan.replacingPlan(planned, listOf(oldEvent, snooze, oldSnooze, test), NOW))
    }

    @Test fun replacingPlanKeepsUpcomingReRings() {
        val reRing = ring("${BootPlan.RERING_PREFIX}1", 4)
        val spent = ring("${BootPlan.RERING_PREFIX}0", -1)
        val planned = listOf(ring("e1_100|0", 30))
        assertEquals(listOf(reRing) + planned, BootPlan.replacingPlan(planned, listOf(spent, reRing), NOW))
    }

    @Test fun aRingHeldByTheOSStaysInThePlanUntilItIsDelivered() {
        val at = java.time.Instant.ofEpochSecond(1_800_000_000)
        val due = BootPlan.Ring("a_1|tenMinutes", "Standup", at.plusSeconds(600), at.minusSeconds(1))
        val stale = due.copy(key = "gone_1|tenMinutes")
        assertEquals(listOf(due), BootPlan.replacingPlan(emptyList(), listOf(due, stale), at, held = setOf(due.key)))
    }
}
