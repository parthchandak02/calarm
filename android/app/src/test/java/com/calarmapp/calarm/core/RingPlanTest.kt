package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RingPlanTest {
    private fun groups(vararg events: ScheduleEvent) = AlarmPlanner.plan(events.toList(), NOW).groups

    @Test fun aDeletedMeetingsRingAndCardAreCancelled() {
        val kept = event(id = "k_1", startMinutesFromNow = 60)
        val previous = setOf("k_1|tenMinutes", "card|k_1|tenMinutes", "gone_1|tenMinutes", "card|gone_1|tenMinutes")
        val plan = RingPlan.of(groups(kept), CountdownLead.FIVE, previous, NOW)
        assertEquals(setOf("gone_1|tenMinutes", "card|gone_1|tenMinutes"), plan.toCancel)
        assertEquals(setOf("k_1|tenMinutes", "card|k_1|tenMinutes"), plan.wanted)
    }

    @Test fun aMovedMeetingCancelsItsOldOccurrenceKey() {
        val moved = event(id = "m_200", startMinutesFromNow = 90)
        val plan = RingPlan.of(groups(moved), CountdownLead.OFF, setOf("m_100|tenMinutes"), NOW)
        assertEquals(setOf("m_100|tenMinutes"), plan.toCancel)
        assertEquals(setOf("m_200|tenMinutes"), plan.rings.keys)
    }

    @Test fun everyPreviousKeyIsCancelledWhenNothingIsArmed() {
        val previous = setOf("a_1|tenMinutes", "card|a_1|tenMinutes")
        val plan = RingPlan.of(emptyList(), CountdownLead.FIVE, previous, NOW)
        assertEquals(previous, plan.toCancel)
        assertTrue(plan.wanted.isEmpty())
        assertNull(plan.showNow)
    }

    @Test fun aSyncSecondsBeforeOrAfterARingLeavesItWithTheOS() {
        val ring = event(id = "r_1", startMinutesFromNow = 60)
        val fire = AlarmOffset.TEN_MINUTES.fireTime(ring.start)
        for (offsetSeconds in listOf(-1L, 0L, 5L)) {
            val now = fire.plusSeconds(offsetSeconds)
            val planned = AlarmPlanner.plan(listOf(ring), now)
            val plan = RingPlan.of(planned.groups, CountdownLead.OFF, setOf("r_1|tenMinutes"), now, planned.inFlight)
            assertTrue("cancelled at $offsetSeconds s", plan.toCancel.isEmpty())
            assertEquals(setOf("r_1|tenMinutes"), plan.wanted)
            assertTrue(plan.rings.isEmpty())
        }
    }

    @Test fun aRingInFlightIsStillCancelledWhenTurnedOffPausedOrLongOver() {
        val ring = event(id = "r_1", startMinutesFromNow = 60)
        val now = AlarmOffset.TEN_MINUTES.fireTime(ring.start).minusSeconds(1)
        val previous = setOf("r_1|tenMinutes")
        fun cancelled(plan: AlarmPlanner.Plan, at: java.time.Instant) = RingPlan.of(plan.groups, CountdownLead.OFF, previous, at, plan.inFlight).toCancel
        assertEquals(previous, cancelled(AlarmPlanner.plan(listOf(ring.copy(alarmOffsets = emptyList())), now), now))
        assertEquals(previous, cancelled(AlarmPlanner.plan(listOf(ring), now, now.plusSeconds(3600)), now))
        assertEquals(previous, cancelled(AlarmPlanner.plan(listOf(ring), now.plusSeconds(120)), now.plusSeconds(120)))
    }

    @Test fun aRingNeverHandedToTheOSIsNotRecordedAsHeld() {
        val ring = event(id = "r_1", startMinutesFromNow = 60)
        val now = AlarmOffset.TEN_MINUTES.fireTime(ring.start).minusSeconds(1)
        val planned = AlarmPlanner.plan(listOf(ring), now)
        assertTrue(RingPlan.of(planned.groups, CountdownLead.OFF, emptySet(), now, planned.inFlight).wanted.isEmpty())
    }

    @Test fun offLeadSetsRingsButNoCards() {
        val plan = RingPlan.of(groups(event(id = "a_1"), event(id = "b_1", startMinutesFromNow = 120)), CountdownLead.OFF, emptySet(), NOW)
        assertEquals(2, plan.rings.size)
        assertTrue(plan.futureCards.isEmpty())
        assertNull(plan.showNow)
        assertTrue(plan.wanted.none(RingPlan::isCardKey))
    }

    @Test fun aRingInsideItsLeadShowsItsCardNowInsteadOfSchedulingIt() {
        // Rings in 3 minutes with a 5-minute lead: the card is already due.
        val soon = event(id = "s_1", startMinutesFromNow = 13)
        val later = event(id = "l_1", startMinutesFromNow = 120)
        val plan = RingPlan.of(groups(soon, later), CountdownLead.FIVE, emptySet(), NOW)
        assertEquals("card|s_1|tenMinutes", plan.showNow?.key)
        assertEquals(listOf("card|l_1|tenMinutes"), plan.futureCards.map { it.key })
        assertEquals(NOW.plusSeconds(105 * 60), plan.futureCards.single().start)
    }

    @Test fun alwaysLeadShowsOnlyTheNextRingsCardNow() {
        val plan = RingPlan.of(
            groups(event(id = "b_1", startMinutesFromNow = 120), event(id = "a_1", startMinutesFromNow = 60)),
            CountdownLead.ALWAYS, emptySet(), NOW,
        )
        assertEquals("card|a_1|tenMinutes", plan.showNow?.key)
        assertEquals(listOf("card|b_1|tenMinutes"), plan.futureCards.map { it.key })
        assertEquals(plan.rings.getValue("a_1|tenMinutes").fireTime, plan.futureCards.single().start)
    }

    @Test fun severalMeetingsVanishingAtOnceIsABadRead() {
        val ahead = listOf("a_1", "b_1").map { EventContinuity.Occurrence.of(event(id = it)) }
        val past = EventContinuity.Occurrence.of(event(id = "c_1", startMinutesFromNow = -60))
        assertTrue(RingPlan.isSuspiciousEmpty(0, ahead, NOW))
        assertFalse("something was read", RingPlan.isSuspiciousEmpty(1, ahead, NOW))
        assertFalse("one meeting may be deleted", RingPlan.isSuspiciousEmpty(0, listOf(ahead[0], past), NOW))
    }

    @Test fun sameMinuteMeetingsShareOneRingKey() {
        val plan = RingPlan.of(groups(event(id = "a_1"), event(id = "b_1")), CountdownLead.OFF, emptySet(), NOW)
        assertEquals(setOf("a_1|tenMinutes"), plan.rings.keys)
        assertEquals("Standup + 1 more", plan.rings.values.single().title)
    }
}
