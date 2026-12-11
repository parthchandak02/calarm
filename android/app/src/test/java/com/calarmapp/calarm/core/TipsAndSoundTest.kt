package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TipsAndSoundTest {
    @Test fun tipsShowOneAtATimeInOrder() {
        assertEquals(Tip.CONNECT_CALENDAR, Tip.current(emptySet(), hasCalendarAccess = false, hasEvents = false))
        assertNull(Tip.current(emptySet(), hasCalendarAccess = true, hasEvents = false))
        assertEquals(Tip.ARM_ALARM, Tip.current(emptySet(), hasCalendarAccess = true, hasEvents = true))
        assertEquals(Tip.BULK_ALARMS, Tip.current(setOf("arm", "open"), hasCalendarAccess = true, hasEvents = true))
        assertNull(Tip.current(Tip.entries.map { it.key }.toSet(), hasCalendarAccess = true, hasEvents = true))
    }

    @Test fun returningUserSkipsTips() {
        assertTrue(Tip.isReturningUser(calendarAccessGranted = true, hasSavedPreferences = false))
        assertTrue(Tip.isReturningUser(calendarAccessGranted = false, hasSavedPreferences = true))
        assertFalse(Tip.isReturningUser(calendarAccessGranted = false, hasSavedPreferences = false))
    }

    @Test fun savedPreferencesAreNoticed() {
        val prefs = EventAlarmPreferences(InMemoryStore())
        assertFalse(prefs.hasSavedPreferences)
        prefs.defaultOffset = AlarmOffset.FIVE_MINUTES
        assertTrue(prefs.hasSavedPreferences)
    }

    @Test fun doNotDisturbVibratesOnlyWhenAskedAndOn() {
        assertFalse(SoundPolicy.vibrates(vibrateSetting = false, vibrateDuringDnd = false, dndOn = true))
        assertFalse(SoundPolicy.vibrates(vibrateSetting = false, vibrateDuringDnd = true, dndOn = false))
        assertTrue(SoundPolicy.vibrates(vibrateSetting = false, vibrateDuringDnd = true, dndOn = true))
        assertTrue(SoundPolicy.vibrates(vibrateSetting = true, vibrateDuringDnd = false, dndOn = false))
        assertEquals("vibrate (Do Not Disturb)", SoundPolicy.label(false, true, true))
        assertEquals("ring", SoundPolicy.label(false, true, false))
    }
}
