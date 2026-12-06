package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Test

class CountdownWindowTest {
    private fun min(m: Long) = NOW.plusSeconds(m * 60)

    @Test fun fiveMinutesBeforeEachRing() =
        assertEquals(listOf(min(25), min(55)), CountdownWindow.starts(listOf(min(30), min(60)), CountdownLead.FIVE, NOW))

    @Test fun windowNeverStartsBeforePreviousRing() =
        assertEquals(listOf(min(20), min(30)), CountdownWindow.starts(listOf(min(30), min(32)), CountdownLead.TEN, NOW))

    @Test fun windowAlreadyOpenShowsNow() =
        assertEquals(listOf(NOW), CountdownWindow.starts(listOf(min(3)), CountdownLead.FIVE, NOW))

    @Test fun alwaysChainsFromNowThenEachRing() =
        assertEquals(listOf(NOW, min(30)), CountdownWindow.starts(listOf(min(30), min(90)), CountdownLead.ALWAYS, NOW))

    @Test fun offShowsNothing() =
        assertEquals(listOf<java.time.Instant?>(null), CountdownWindow.starts(listOf(min(30)), CountdownLead.OFF, NOW))

    @Test fun sameInstantAsPreviousRingGetsNoCard() =
        assertEquals(listOf(min(25), null), CountdownWindow.starts(listOf(min(30), min(30)), CountdownLead.FIVE, NOW))

    @Test fun storedLeadRoundTrips() {
        val prefs = EventAlarmPreferences(InMemoryStore())
        assertEquals(CountdownLead.FIVE, prefs.countdownLead)
        prefs.countdownLead = CountdownLead.OFF
        assertEquals(CountdownLead.OFF, prefs.countdownLead)
    }
}
