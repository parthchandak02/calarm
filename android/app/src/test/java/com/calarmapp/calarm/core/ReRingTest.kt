package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Duration

class ReRingTest {
    private val calendarKey = "e1_100|0"

    @Test fun defaultIsFiveMinutesUnderTheSharedKey() {
        val prefs = EventAlarmPreferences(InMemoryStore())
        assertEquals(ReRing.Option.FIVE, prefs.reRing)
        assertEquals("calarm.alarm.reRingMinutes", ReRing.KEY)
    }

    @Test fun settingRoundTripsAndUnknownValuesFallBackToTheDefault() {
        val store = InMemoryStore()
        val prefs = EventAlarmPreferences(store)
        prefs.reRing = ReRing.Option.OFF
        assertEquals("0", store.getString(ReRing.KEY))
        assertEquals(ReRing.Option.OFF, prefs.reRing)
        prefs.reRing = ReRing.Option.TEN
        assertEquals(ReRing.Option.TEN, prefs.reRing)
        store.putString(ReRing.KEY, "7")
        assertEquals(ReRing.Option.FIVE, prefs.reRing)
    }

    @Test fun pickerOffersOffTwoFiveTen() {
        assertEquals(listOf("OFF", "2", "5", "10"), ReRing.Option.entries.map { it.label })
    }

    @Test fun onlyCalendarRingsReRing() {
        assertTrue(ReRing.reRings(calendarKey, ReRing.Option.FIVE))
        assertFalse(ReRing.reRings(calendarKey, ReRing.Option.OFF))
        assertFalse(ReRing.reRings("${BootPlan.SNOOZE_PREFIX}1", ReRing.Option.FIVE))
        assertFalse(ReRing.reRings("${BootPlan.TEST_PREFIX}1", ReRing.Option.FIVE))
        assertFalse(ReRing.reRings("", ReRing.Option.FIVE))
    }

    @Test fun aReRingThatRingsOutDoesNotReRingAgain() {
        val key = ReRing.reRingKey(NOW)
        assertTrue(ReRing.isReRing(key))
        assertFalse(ReRing.reRings(key, ReRing.Option.TWO))
        assertEquals(ReRing.MAX_RING, ReRing.ringDuration(key, ReRing.Option.TWO))
    }

    @Test fun aRingThatWillReRingSoundsShorterButCoverageNeverShrinks() {
        assertEquals(Duration.ofMinutes(3), ReRing.ringDuration(calendarKey, ReRing.Option.FIVE))
        assertEquals(Duration.ofMinutes(10), ReRing.ringDuration(calendarKey, ReRing.Option.OFF))
        for (option in ReRing.Option.entries.filter { it != ReRing.Option.OFF }) {
            val sounding = ReRing.ringDuration(calendarKey, option) + ReRing.ringDuration(ReRing.reRingKey(NOW), option)
            assertTrue(sounding >= ReRing.MAX_RING)
        }
    }

    @Test fun reRingIsTheChosenGapAfterTheRingRangOut() {
        assertEquals(NOW.plusSeconds(120), ReRing.reRingTime(NOW, ReRing.Option.TWO))
        assertEquals(NOW.plusSeconds(600), ReRing.reRingTime(NOW, ReRing.Option.TEN))
    }

    @Test fun logLines() {
        assertEquals("rang again: Standup", ReRing.logText("Standup"))
        assertEquals("Standup: rang unanswered · rings again in 5 min", ReRing.unansweredText("Standup", calendarKey, ReRing.Option.FIVE))
        assertEquals("Standup: rang unanswered", ReRing.unansweredText("Standup", calendarKey, ReRing.Option.OFF))
    }
}
