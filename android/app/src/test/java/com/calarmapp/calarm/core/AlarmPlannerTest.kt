package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Test

class AlarmPlannerTest {
    @Test fun sameMinuteRingsOnceWithTitledLead() {
        val busy = event(id = "b_1", title = "Busy", busyOnly = true)
        val titled = event(id = "t_1", title = "Flight")
        // Titled events lead busy blocks; ties between titled ones break by ID.
        val other = event(id = "o_1", title = "Gmail flight")
        val plan = AlarmPlanner.plan(listOf(busy, titled, other), NOW)
        assertEquals(1, plan.groups.size)
        assertEquals("o_1", plan.groups[0].primary.occurrenceId)
        assertEquals("Gmail flight + 2 more", plan.groups[0].title)
    }

    @Test fun pastRingsAreDroppedAndImminentOnesAreTooSoon() {
        val past = event(id = "p_1", startMinutesFromNow = 5)
        val imminent = event(id = "i_1", offsets = listOf(AlarmOffset.AT_EVENT_TIME)).copy(start = NOW.plusSeconds(1))
        val fine = event(id = "f_1", startMinutesFromNow = 30)
        val plan = AlarmPlanner.plan(listOf(past, imminent, fine), NOW)
        assertEquals(listOf("f_1"), plan.groups.map { it.primary.occurrenceId })
        assertEquals(listOf("i_1"), plan.tooSoon.map { it.occurrenceId })
    }

    @Test fun multipleOffsetsBecomeSeparateRingsInOrder() {
        val e = event(offsets = listOf(AlarmOffset.ONE_MINUTE, AlarmOffset.THIRTY_MINUTES), startMinutesFromNow = 120)
        val plan = AlarmPlanner.plan(listOf(e), NOW)
        assertEquals(listOf(AlarmOffset.THIRTY_MINUTES, AlarmOffset.ONE_MINUTE), plan.groups.map { it.primary.offset })
        assertEquals("e1_100|thirtyMinutes", plan.groups[0].primary.key)
    }
}
