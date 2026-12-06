package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CalendarSelectionPolicyTest {
    @Test fun anyOffOffersTurnAllOn() =
        assertEquals(CalendarBulkAction.TURN_ALL_ON, CalendarSelectionPolicy.bulkAction(listOf(true, false)))

    @Test fun allOnOffersTurnAllOff() =
        assertEquals(CalendarBulkAction.TURN_ALL_OFF, CalendarSelectionPolicy.bulkAction(listOf(true, true)))

    @Test fun noCalendarsNoAction() = assertNull(CalendarSelectionPolicy.bulkAction(emptyList()))
}
