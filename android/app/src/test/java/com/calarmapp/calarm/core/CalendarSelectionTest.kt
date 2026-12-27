package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CalendarSelectionTest {
    @Test fun aNewCalendarRingsUnlessItIsHidden() {
        val untouched = CalendarSelection()
        assertTrue(untouched.isOn("1", hidden = false))
        assertFalse(untouched.isOn("1", hidden = true))
    }

    @Test fun aHiddenCalendarCanBeTurnedOnAndOff() {
        val on = CalendarSelection().turning(listOf("1"), on = true, hidden = setOf("1"))
        assertTrue(on.isOn("1", hidden = true))
        assertTrue("shown again in the calendar app", on.isOn("1", hidden = false))
        val off = on.turning(listOf("1"), on = false, hidden = setOf("1"))
        assertFalse(off.isOn("1", hidden = true))
        assertFalse("off by hand stays off once shown", off.isOn("1", hidden = false))
    }

    @Test fun hidingACalendarThatWasOnTurnsItOff() {
        val on = CalendarSelection(disabled = setOf("1")).turning(listOf("1"), on = true, hidden = emptySet())
        assertTrue(on.isOn("1", hidden = false))
        assertFalse(on.isOn("1", hidden = true))
    }

    @Test fun theChoicePersists() {
        val prefs = EventAlarmPreferences(InMemoryStore())
        val selection = CalendarSelection(setOf("3"), setOf("4"))
        prefs.calendarSelection = selection
        assertEquals(selection, prefs.calendarSelection)
    }
}
