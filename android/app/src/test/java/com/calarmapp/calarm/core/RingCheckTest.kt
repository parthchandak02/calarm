package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

class RingCheckTest {
    private val start = Instant.ofEpochSecond(1_800_000_000)
    private val occurrence = OccurrenceId.of("42", start).rawValue

    @Test fun anUnchangedMeetingIsStillOn() {
        assertEquals(RingCheck.Lookup.STILL_ON, RingCheck.lookup(occurrence, listOf(RingCheck.Row(start, false))))
    }

    @Test fun aMovedMeetingIsGone() {
        assertEquals(RingCheck.Lookup.GONE, RingCheck.lookup(occurrence, listOf(RingCheck.Row(start.plusSeconds(1800), false))))
    }

    @Test fun aDeletedMeetingIsGone() {
        assertEquals(RingCheck.Lookup.GONE, RingCheck.lookup(occurrence, emptyList()))
    }

    @Test fun aCancelledMeetingIsGone() {
        assertEquals(RingCheck.Lookup.GONE, RingCheck.lookup(occurrence, listOf(RingCheck.Row(start, true))))
    }

    @Test fun secondsOfClockDifferenceAreTheSameMeeting() {
        assertEquals(RingCheck.Lookup.STILL_ON, RingCheck.lookup(occurrence, listOf(RingCheck.Row(start.plusSeconds(30), false))))
    }

    @Test fun aFailedQueryOrAnUnreadableIdIsUnknown() {
        assertEquals(RingCheck.Lookup.UNKNOWN, RingCheck.lookup(occurrence, null))
        assertEquals(RingCheck.Lookup.UNKNOWN, RingCheck.lookup("garbage", emptyList()))
    }

    @Test fun skipsOnlyWhenEveryMeetingInTheRingIsGone() {
        val key = "${occurrence}|0"
        assertTrue(RingCheck.shouldSkip(key, listOf(RingCheck.Lookup.GONE, RingCheck.Lookup.GONE)))
        assertFalse(RingCheck.shouldSkip(key, listOf(RingCheck.Lookup.GONE, RingCheck.Lookup.STILL_ON)))
        assertFalse(RingCheck.shouldSkip(key, listOf(RingCheck.Lookup.GONE, RingCheck.Lookup.UNKNOWN)))
        assertFalse(RingCheck.shouldSkip(key, emptyList()))
    }

    @Test fun snoozesTestsAndReRingsAlwaysRing() {
        val gone = listOf(RingCheck.Lookup.GONE)
        assertFalse(RingCheck.shouldSkip("${BootPlan.SNOOZE_PREFIX}1", gone))
        assertFalse(RingCheck.shouldSkip("${BootPlan.TEST_PREFIX}1", gone))
        assertFalse(RingCheck.shouldSkip("${ReRing.PREFIX}1", gone))
    }
}
