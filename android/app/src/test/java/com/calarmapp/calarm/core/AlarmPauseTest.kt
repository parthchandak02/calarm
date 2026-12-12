package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.util.Locale

/** Settings → Alarms → Pause all alarms. iOS `AlarmPauseTests` checks the same cases. */
class AlarmPauseTest {
    private val until: Instant = NOW.plusSeconds(3 * 86_400)

    @Test fun noPauseWithholdsNothing() {
        assertFalse(AlarmPause.isPaused(null, NOW))
        assertFalse(AlarmPause.withholds(NOW.plusSeconds(60), null, NOW))
    }

    @Test fun ringBeforeTheEndIsWithheld() {
        assertTrue(AlarmPause.isPaused(until, NOW))
        assertTrue(AlarmPause.withholds(until.minusSeconds(1), until, NOW))
    }

    @Test fun ringAtOrAfterTheEndIsScheduled() {
        assertFalse(AlarmPause.withholds(until, until, NOW))
        assertFalse(AlarmPause.withholds(until.plusSeconds(60), until, NOW))
    }

    @Test fun pastPauseIsNoPause() {
        val past = NOW.minusSeconds(60)
        assertNull(AlarmPause.activeUntil(past, NOW))
        assertFalse(AlarmPause.withholds(NOW.minusSeconds(120), past, NOW))
        assertNull("a pause ends at its end, not a second later", AlarmPause.activeUntil(NOW, NOW))
    }

    @Test fun pauseEndsAtMidnightStartingTheResumeDay() {
        assertEquals(Instant.parse("2026-12-15T00:00:00Z"), AlarmPause.end(LocalDate.of(2026, 12, 15), ZoneOffset.UTC))
        assertEquals(LocalDate.of(2026, 12, 13), AlarmPause.earliestResumeDay(Instant.parse("2026-12-12T23:00:00Z"), ZoneOffset.UTC))
    }

    @Test fun dayTextMatchesIos() {
        val day = Instant.parse("2026-12-14T00:00:00Z")
        assertEquals("Mon 14 Dec", AlarmPause.dayText(day, ZoneOffset.UTC, Locale.US))
        assertEquals("paused until Mon 14 Dec", AlarmPause.pausedLogText(day, ZoneOffset.UTC, Locale.US))
    }

    @Test fun plannerSkipsOnlyRingsInsideThePause() {
        val inside = event(id = "inside_1", startMinutesFromNow = 3 * 24 * 60 - 60)
        val boundary = event(id = "boundary_1", startMinutesFromNow = 3 * 24 * 60, offsets = listOf(AlarmOffset.AT_EVENT_TIME))
        val after = event(id = "after_1", startMinutesFromNow = 3 * 24 * 60 + 60)
        val events = listOf(inside, boundary, after)

        val paused = AlarmPlanner.plan(events, NOW, until)
        assertEquals(listOf("boundary_1", "after_1"), paused.groups.map { it.primary.occurrenceId })
        assertTrue(paused.tooSoon.isEmpty())

        val expired = AlarmPlanner.plan(events, NOW, NOW.minusSeconds(1))
        assertEquals(listOf("inside_1", "boundary_1", "after_1"), expired.groups.map { it.primary.occurrenceId })
    }

    @Test fun pausedRingTooSoonIsNotReported() {
        val imminent = event(id = "i_1", offsets = listOf(AlarmOffset.AT_EVENT_TIME)).copy(start = NOW.plusSeconds(1))
        assertTrue(AlarmPlanner.plan(listOf(imminent), NOW, until).tooSoon.isEmpty())
    }

    @Test fun pauseIsStoredUnderTheSharedKeyWithoutTouchingArming() {
        val store = InMemoryStore()
        val prefs = EventAlarmPreferences(store)
        prefs.setAlarmOffsets(listOf(AlarmOffset.TEN_MINUTES), "e1_100")
        prefs.pausedUntil = until
        assertEquals(until.toEpochMilli().toString(), store.getString("calarm.alarm.pausedUntil"))
        assertEquals(until, prefs.pausedUntil)
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.alarmOffsets("e1_100"))
        prefs.pausedUntil = null
        assertNull(store.getString("calarm.alarm.pausedUntil"))
    }
}
