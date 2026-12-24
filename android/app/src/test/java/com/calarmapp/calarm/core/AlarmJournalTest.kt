package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

class AlarmJournalTest {
    private val fire: Instant = NOW.minusSeconds(10 * 60)
    private val armedAt = NOW.minusSeconds(60 * 60).toEpochMilli()
    private fun scheduled(key: String = "e_1|tenMinutes") =
        AlarmJournal.Entry(AlarmJournal.Kind.SCHEDULED, key, armedAt, fire.toEpochMilli(), "Standup", listOf("e_1"))
    private fun at(kind: AlarmJournal.Kind, secondsAfterFire: Long, key: String = "e_1|tenMinutes") =
        AlarmJournal.Entry(kind, key, fire.plusSeconds(secondsAfterFire).toEpochMilli())

    @Test fun ringThatNeverFiredIsMissed() {
        val missed = AlarmJournal.missed(listOf(scheduled()), NOW)
        assertEquals(listOf(AlarmJournal.Missed("e_1|tenMinutes", "Standup", fire, listOf("e_1"))), missed)
    }

    @Test fun ringThatRangOutUnansweredIsMissed() {
        assertEquals(1, AlarmJournal.missed(listOf(scheduled(), at(AlarmJournal.Kind.RANG, 0), at(AlarmJournal.Kind.TIMED_OUT, 600)), NOW).size)
    }

    @Test fun stoppedOrSnoozedRingIsNotMissed() {
        assertTrue(AlarmJournal.missed(listOf(scheduled(), at(AlarmJournal.Kind.RANG, 0), at(AlarmJournal.Kind.STOPPED, 20)), NOW).isEmpty())
        assertTrue(AlarmJournal.missed(listOf(scheduled(), at(AlarmJournal.Kind.RANG, 0), at(AlarmJournal.Kind.SNOOZED, 20)), NOW).isEmpty())
    }

    @Test fun ringingNowIsNotMissed() {
        assertTrue(AlarmJournal.missed(listOf(scheduled(), at(AlarmJournal.Kind.RANG, 0)), NOW).isEmpty())
    }

    @Test fun cancelBeforeTheRingWithdrawsIt() {
        assertTrue(AlarmJournal.missed(listOf(scheduled(), at(AlarmJournal.Kind.CANCELLED, -300)), NOW).isEmpty())
    }

    @Test fun cleanupAfterTheRingDoesNotEraseAMiss() {
        assertEquals(1, AlarmJournal.missed(listOf(scheduled(), at(AlarmJournal.Kind.CANCELLED, 120)), NOW).size)
    }

    @Test fun withinGraceOrOlderThanADayIsNotListed() {
        assertTrue(AlarmJournal.missed(listOf(scheduled()), fire.plusSeconds(60)).isEmpty())
        assertTrue(AlarmJournal.missed(listOf(scheduled()), fire.plusSeconds(25 * 3600)).isEmpty())
    }

    @Test fun anAlarmArmedDaysAheadIsStillNoticedWhenItNeverRings() {
        val store = InMemoryStore()
        val early = NOW.minusSeconds(6 * 86_400)
        AlarmJournal.record(store, listOf(scheduled().copy(atMillis = early.toEpochMilli())), early)
        AlarmJournal.record(store, listOf(at(AlarmJournal.Kind.STOPPED, -7200).copy(key = "other")), NOW)
        assertEquals(1, AlarmJournal.missed(AlarmJournal.load(store), NOW).size)
    }

    @Test fun recordKeepsTwoDays() {
        val store = InMemoryStore()
        val old = AlarmJournal.Entry(AlarmJournal.Kind.RANG, "old", NOW.minusSeconds(3 * 86_400).toEpochMilli())
        AlarmJournal.record(store, listOf(old), NOW.minusSeconds(3 * 86_400))
        AlarmJournal.record(store, listOf(scheduled()), NOW)
        assertEquals(listOf(scheduled()), AlarmJournal.load(store))
    }
}
