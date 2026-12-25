package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Mirrors iOS `EventContinuityTests`. */
class EventContinuityTest {
    private fun occ(base: String, title: String = "Standup", start: Long, length: Long = 1800, series: String? = null): EventContinuity.Occurrence {
        val s = NOW.epochSecond + start
        return EventContinuity.Occurrence(OccurrenceId(base, s).rawValue, title, s, s + length, series)
    }

    private fun carried(removed: List<EventContinuity.Occurrence>, added: List<EventContinuity.Occurrence>) =
        EventContinuity.carriedSettings(removed, added, added, NOW)

    @Test fun movedMeetingKeepsItsSetting() {
        val old = occ("42", start = 3600)
        val moved = occ("42", start = 7200)
        assertEquals(mapOf(old.id to moved.id), carried(listOf(old), listOf(moved)))
    }

    @Test fun recreatedEventKeepsItsSettingBySameTitleAndStart() {
        val old = occ("42", start = 3600)
        val recreated = occ("99", start = 3600)
        assertEquals(mapOf(old.id to recreated.id), carried(listOf(old), listOf(recreated)))
    }

    @Test fun endedEventIsNotCarriedToTheNextOccurrence() {
        val ended = occ("7", start = -3600, length = 1800)
        val nextWeek = occ("7", start = 7 * 86_400)
        assertTrue(carried(listOf(ended), listOf(nextWeek)).isEmpty())
    }

    @Test fun recurringSeriesPicksTheNearestOccurrence() {
        val old = occ("7", start = 3600)
        val near = occ("7", start = 5400)
        val far = occ("7", start = 86_400 + 3600)
        assertEquals(mapOf(old.id to near.id), carried(listOf(old), listOf(far, near)))
    }

    @Test fun eachNewOccurrenceReceivesAtMostOneSetting() {
        val first = occ("1", title = "Sync", start = 3600)
        val second = occ("2", title = "Sync", start = 3600)
        val only = occ("3", title = "Sync", start = 3600)
        val moves = carried(listOf(first, second), listOf(only))
        assertEquals(1, moves.size)
        assertEquals(setOf(only.id), moves.values.toSet())
    }

    @Test fun unrelatedNewEventReceivesNothing() {
        assertTrue(carried(listOf(occ("1", start = 3600)), listOf(occ("2", title = "Lunch", start = 7200))).isEmpty())
    }

    @Test fun seriesOccurrenceMoreThanADayAwayIsNotTheSameMeeting() {
        assertTrue(carried(listOf(occ("7", start = 3600, series = "s")), listOf(occ("7", start = 7 * 86_400 + 3600, series = "s"))).isEmpty())
    }

    @Test fun aOneOffMeetingMayMoveByDays() {
        val old = occ("7", start = 3600)
        val moved = occ("7", start = 3 * 86_400)
        assertEquals(mapOf(old.id to moved.id), carried(listOf(old), listOf(moved)))
    }

    @Test fun aMovedOccurrenceWithARowOfItsOwnKeepsItsSetting() {
        val old = occ("7", start = 3600, series = "android:1:7")
        val moved = occ("99", start = 5400, series = "android:1:7")
        assertEquals(mapOf(old.id to moved.id), carried(listOf(old), listOf(moved)))
    }

    @Test fun copyInsertedASyncBeforeTheOriginalWasRemovedStillMatches() {
        val original = occ("1", start = 3600)
        val copy = occ("2", start = 3600)
        assertEquals(mapOf(original.id to copy.id), EventContinuity.carriedSettings(listOf(original), emptyList(), listOf(copy), NOW))
    }

    @Test fun olderOccurrenceIsOnlyMatchedBySameTitleAndStart() {
        val old = occ("7", start = 3600)
        val listed = occ("7", start = 5400)
        assertTrue(EventContinuity.carriedSettings(listOf(old), emptyList(), listOf(listed), NOW).isEmpty())
    }

    @Test fun moveOverridesTransfersTheSettingAndKeepsAnExistingTarget() {
        val prefs = EventAlarmPreferences(InMemoryStore())
        prefs.setAlarmOffsets(listOf(AlarmOffset.TEN_MINUTES), "from_1")
        prefs.setAlarmOffsets(listOf(AlarmOffset.FIVE_MINUTES), "kept_1")
        prefs.setAlarmOffsets(emptyList(), "target_1")
        prefs.moveOverrides(mapOf("from_1" to "to_1", "kept_1" to "target_1"))
        assertFalse(prefs.hasOverride("from_1"))
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.alarmOffsets("to_1"))
        assertEquals(emptyList<AlarmOffset>(), prefs.alarmOffsets("target_1"))
        assertEquals(listOf(AlarmOffset.FIVE_MINUTES), prefs.alarmOffsets("kept_1"))
    }

    @Test fun lastSyncedOccurrencesRoundTrip() {
        val prefs = EventAlarmPreferences(InMemoryStore())
        val list = listOf(occ("1", start = 60), occ("2", title = "Lunch", start = 120))
        prefs.lastSyncedOccurrences = list
        assertEquals(list, prefs.lastSyncedOccurrences)
    }
}
