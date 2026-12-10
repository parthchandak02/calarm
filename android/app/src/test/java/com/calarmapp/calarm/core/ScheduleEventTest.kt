package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScheduleEventTest {
    @Test fun nextAlarmIsTheSoonestFutureRing() {
        val e = event(offsets = listOf(AlarmOffset.ONE_MINUTE, AlarmOffset.THIRTY_MINUTES), startMinutesFromNow = 20)
        assertEquals(NOW.plusSeconds(19 * 60), e.nextAlarm(NOW))
        assertEquals(listOf(AlarmOffset.ONE_MINUTE), e.scheduledAlarms(NOW).map { it.offset })
    }

    @Test fun theStartIsNotARing() {
        val e = event(offsets = listOf(AlarmOffset.THIRTY_MINUTES), startMinutesFromNow = 20)
        assertNull(e.nextAlarm(NOW))
        assertTrue(e.isReminderPassed(NOW))
        assertFalse(e.isAlarmInPast(NOW))
    }

    @Test fun anAlarmInThePastOnceTheMeetingHasStarted() {
        val e = event(offsets = listOf(AlarmOffset.TEN_MINUTES), startMinutesFromNow = -5)
        assertTrue(e.isAlarmInPast(NOW))
        assertFalse(e.isReminderPassed(NOW))
        assertFalse(e.isUpcoming(NOW))
    }

    @Test fun anUnarmedEventIsNeverReportedMissed() {
        val e = event(offsets = emptyList(), startMinutesFromNow = -5)
        assertFalse(e.alarmEnabled)
        assertFalse(e.isAlarmInPast(NOW))
        assertFalse(e.isReminderPassed(NOW))
    }

    @Test fun aRingExactlyNowHasAlreadyGone() {
        val e = event(offsets = listOf(AlarmOffset.AT_EVENT_TIME), startMinutesFromNow = 0)
        assertTrue(e.scheduledAlarms(NOW).isEmpty())
    }
}
