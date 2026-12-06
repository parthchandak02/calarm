package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AlarmOffsetTest {
    @Test fun rawValuesMatchIos() {
        assertEquals(
            listOf("noAlarm", "atEventTime", "oneMinute", "fiveMinutes", "tenMinutes", "thirtyMinutes", "sixtyMinutes", "oneDayBefore"),
            AlarmOffset.entries.map { it.rawValue },
        )
    }

    @Test fun fireTimeSubtractsLead() {
        assertEquals(NOW.minusSeconds(600), AlarmOffset.TEN_MINUTES.fireTime(NOW))
        assertEquals(NOW, AlarmOffset.AT_EVENT_TIME.fireTime(NOW))
    }

    @Test fun nearestMigratesMinutes() {
        assertEquals(AlarmOffset.FIVE_MINUTES, AlarmOffset.nearest(4))
        assertEquals(AlarmOffset.SIXTY_MINUTES, AlarmOffset.nearest(50))
        assertEquals(AlarmOffset.AT_EVENT_TIME, AlarmOffset.nearest(0))
    }

    @Test fun fetchHorizonCoversDayBeforeAlarm() = assertEquals(8, AlarmOffset.recommendedFetchDays)

    @Test fun enablingFallbackNeverReturnsNoAlarm() {
        assertEquals(AlarmOffset.TEN_MINUTES, AlarmOffset.NO_ALARM.enablingFallback)
        assertEquals(AlarmOffset.ONE_MINUTE, AlarmOffset.ONE_MINUTE.enablingFallback)
    }

    @Test fun unknownRawValueIsNull() = assertNull(AlarmOffset.fromRaw("twoHours"))
}
