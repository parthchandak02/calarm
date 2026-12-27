package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CalendarRowsTest {
    private val later = NOW.plusSeconds(3600)

    private fun include(allDay: Boolean = false, cancelled: Boolean = false, on: Boolean = true, end: java.time.Instant = later) =
        CalendarRows.include(allDay, cancelled, on, end, NOW)

    @Test fun anOrdinaryTimedEventIsKept() = assertTrue(include())

    @Test fun allDayCancelledAndSwitchedOffCalendarsAreDropped() {
        assertFalse(include(allDay = true))
        assertFalse(include(cancelled = true))
        assertFalse(include(on = false))
    }

    @Test fun aMeetingInProgressIsKeptAndAnEndedOneIsNot() {
        assertTrue(include(end = NOW.plusSeconds(1)))
        assertFalse(include(end = NOW))
        assertFalse(include(end = NOW.minusSeconds(60)))
    }

    @Test fun untitledAndBlankFieldsStillShow() {
        assertEquals("(No title)", CalendarRows.title(null))
        assertEquals("(No title)", CalendarRows.title("   "))
        assertEquals("Standup", CalendarRows.title("Standup"))
        assertNull(CalendarRows.location(" "))
        assertEquals("Room 4", CalendarRows.location("Room 4"))
    }
}
