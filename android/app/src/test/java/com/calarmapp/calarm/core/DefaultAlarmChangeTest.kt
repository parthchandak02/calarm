package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DefaultAlarmChangeTest {
    @Test fun offersEveryUpcomingArmedEventOnAnotherTime() {
        val events = listOf(
            event(id = "ten_1", startMinutesFromNow = 120, offsets = listOf(AlarmOffset.TEN_MINUTES)),
            event(id = "two_1", startMinutesFromNow = 120, offsets = listOf(AlarmOffset.ONE_MINUTE, AlarmOffset.THIRTY_MINUTES)),
            event(id = "same_1", startMinutesFromNow = 120, offsets = listOf(AlarmOffset.ONE_MINUTE)),
            event(id = "off_1", startMinutesFromNow = 120, offsets = emptyList()),
            event(id = "started_1", startMinutesFromNow = -1, offsets = listOf(AlarmOffset.TEN_MINUTES)),
        )
        assertEquals(setOf("ten_1", "two_1"), DefaultAlarmChange.eventIdsToAlign(events, AlarmOffset.ONE_MINUTE, NOW))
        assertEquals(DefaultAlarmChange.Offer(AlarmOffset.ONE_MINUTE, 2), DefaultAlarmChange.offer(events, AlarmOffset.ONE_MINUTE, NOW))
    }

    @Test fun noAlarmDefaultNeverDisarms() {
        val events = listOf(event(offsets = listOf(AlarmOffset.TEN_MINUTES)))
        assertTrue(DefaultAlarmChange.eventIdsToAlign(events, AlarmOffset.NO_ALARM, NOW).isEmpty())
        assertNull(DefaultAlarmChange.offer(events, AlarmOffset.NO_ALARM, NOW))
    }
}
