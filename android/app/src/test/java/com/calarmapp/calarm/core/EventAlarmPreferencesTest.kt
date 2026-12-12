package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class EventAlarmPreferencesTest {
    private val prefs = EventAlarmPreferences(InMemoryStore())

    @Test fun newEventsFollowDefault() {
        assertEquals(emptyList<AlarmOffset>(), prefs.alarmOffsets("a_1"))
        prefs.defaultOffset = AlarmOffset.FIVE_MINUTES
        assertEquals(listOf(AlarmOffset.FIVE_MINUTES), prefs.alarmOffsets("a_1"))
    }

    @Test fun explicitOffDoesNotFollowDefault() {
        prefs.defaultOffset = AlarmOffset.FIVE_MINUTES
        prefs.setAlarmOffsets(emptyList(), "a_1")
        assertEquals(emptyList<AlarmOffset>(), prefs.alarmOffsets("a_1"))
    }

    @Test fun setDropsDuplicatesAndNoAlarm() {
        prefs.setAlarmOffsets(listOf(AlarmOffset.ONE_MINUTE, AlarmOffset.NO_ALARM, AlarmOffset.ONE_MINUTE), "a_1")
        assertEquals(listOf(AlarmOffset.ONE_MINUTE), prefs.alarmOffsets("a_1"))
    }

    @Test fun pauseThenResumeRestoresOffsets() {
        prefs.setAlarmOffsets(listOf(AlarmOffset.ONE_MINUTE, AlarmOffset.SIXTY_MINUTES), "a_1")
        prefs.pauseAlarms("a_1")
        assertTrue(prefs.hasPausedAlarms("a_1"))
        assertEquals(emptyList<AlarmOffset>(), prefs.alarmOffsets("a_1"))
        prefs.resumeAlarms("a_1")
        assertEquals(listOf(AlarmOffset.ONE_MINUTE, AlarmOffset.SIXTY_MINUTES), prefs.alarmOffsets("a_1"))
        assertFalse(prefs.hasPausedAlarms("a_1"))
    }

    @Test fun resumeWithoutPausedUsesEnablingFallback() {
        prefs.resumeAlarms("a_1")
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.alarmOffsets("a_1"))
    }

    @Test fun declinedMeetingIsSilentByDefault() {
        prefs.defaultOffset = AlarmOffset.TEN_MINUTES
        assertEquals(emptyList<AlarmOffset>(), prefs.effectiveAlarmOffsets("a_1", isDeclined = true))
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.effectiveAlarmOffsets("a_1", isDeclined = false))
    }

    @Test fun declinedSettingRingsAll() {
        prefs.defaultOffset = AlarmOffset.TEN_MINUTES
        prefs.ringDeclinedEvents = true
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.effectiveAlarmOffsets("a_1", isDeclined = true))
    }

    @Test fun armingDeclinedByHandRings() {
        prefs.defaultOffset = AlarmOffset.TEN_MINUTES
        prefs.toggleArmed("a_1", isDeclined = true)
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.effectiveAlarmOffsets("a_1", isDeclined = true))
    }

    @Test fun ringWhenDeclinedAloneStillFollowsDefault() {
        prefs.defaultOffset = AlarmOffset.FIVE_MINUTES
        prefs.markArmedByHandWhileDeclined("a_1")
        assertEquals(listOf(AlarmOffset.FIVE_MINUTES), prefs.alarmOffsets("a_1"))
    }

    @Test fun toggleArmedPausesWhatIsArmed() {
        prefs.defaultOffset = AlarmOffset.TEN_MINUTES
        prefs.toggleArmed("a_1", isDeclined = false)
        assertEquals(emptyList<AlarmOffset>(), prefs.alarmOffsets("a_1"))
        prefs.toggleArmed("a_1", isDeclined = false)
        assertEquals(listOf(AlarmOffset.TEN_MINUTES), prefs.alarmOffsets("a_1"))
    }

    @Test fun pruneDropsOnlyMatchingOccurrences() {
        prefs.setAlarmOffsets(listOf(AlarmOffset.ONE_MINUTE), "old_100")
        prefs.setAlarmOffsets(listOf(AlarmOffset.ONE_MINUTE), "new_999999999999")
        prefs.pruneOverrides { it.startEpochSeconds > 1000 }
        assertFalse(prefs.hasOverride("old_100"))
        assertTrue(prefs.hasOverride("new_999999999999"))
    }

    @Test fun disabledCalendarsPersist() {
        prefs.disabledCalendarIds = setOf("3", "4")
        assertEquals(setOf("3", "4"), prefs.disabledCalendarIds)
        prefs.disabledCalendarIds = emptySet()
        assertEquals(emptySet<String>(), prefs.disabledCalendarIds)
    }

    @Test fun corruptStoredJsonFailsOpenToDefault() {
        val store = InMemoryStore()
        store.putString(EventAlarmPreferences.KEY_OVERRIDES, "{not json")
        val p = EventAlarmPreferences(store)
        p.defaultOffset = AlarmOffset.ONE_MINUTE
        assertEquals(listOf(AlarmOffset.ONE_MINUTE), p.alarmOffsets("a_1"))
    }

    @Test fun alarmChangeNoticesAreOnUntilTurnedOff() {
        assertTrue(prefs.notifyAlarmChanges)
        prefs.notifyAlarmChanges = false
        assertFalse(prefs.notifyAlarmChanges)
    }

    @Test fun alarmChangeBaselineRoundTrips() {
        assertEquals(null, prefs.alarmChangeBaseline)
        val rings = listOf(AlarmChangeSummary.Ring("a_1", "Standup", 1_800_000_000))
        prefs.alarmChangeBaseline = rings
        assertEquals(rings, prefs.alarmChangeBaseline)
    }
}
