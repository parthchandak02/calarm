package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Test

class SourcePolicyTest {
    @Test fun dedupeCollapsesSameMeetingFromTwoAccounts() {
        val a = event(id = "1_1", title = "Design  Review")
        val b = event(id = "2_1", title = "design review").copy(start = a.start.plusMillis(400))
        assertEquals(listOf("1_1"), SourcePolicy.dedupe(listOf(a, b)).map { it.id })
    }

    @Test fun aDeclinedCopyGivesWayToOneThatIsStillOn() {
        val declined = event(id = "1_1", declined = true, offsets = emptyList())
        val accepted = event(id = "2_1")
        assertEquals(listOf("2_1"), SourcePolicy.dedupe(listOf(declined, accepted)).map { it.id })
        assertEquals(listOf("2_1"), SourcePolicy.dedupe(listOf(accepted, declined)).map { it.id })
    }

    @Test fun dedupeKeepsDifferentTitlesAndSortsByStart() {
        val later = event(id = "b_1", title = "B", startMinutesFromNow = 90)
        val sooner = event(id = "a_1", title = "A", startMinutesFromNow = 30)
        assertEquals(listOf("a_1", "b_1"), SourcePolicy.dedupe(listOf(later, sooner)).map { it.id })
    }

    @Test fun busyTwinHiddenBehindTitledEvent() {
        val titled = event(id = "t_1", title = "1:1", offsets = emptyList())
        val busy = event(id = "b_1", title = "Busy", busyOnly = true, offsets = emptyList())
        assertEquals(listOf("t_1"), SourcePolicy.hidingBusyTwins(listOf(titled, busy)).map { it.id })
    }

    @Test fun ringingBusyBlockStaysUnlessTwinRings() {
        val titled = event(id = "t_1", title = "1:1", offsets = emptyList())
        val busy = event(id = "b_1", title = "Busy", busyOnly = true)
        assertEquals(2, SourcePolicy.hidingBusyTwins(listOf(titled, busy)).size)
        val ringingTitled = titled.copy(alarmOffsets = listOf(AlarmOffset.ONE_MINUTE))
        assertEquals(listOf("t_1"), SourcePolicy.hidingBusyTwins(listOf(ringingTitled, busy)).map { it.id })
    }
}
