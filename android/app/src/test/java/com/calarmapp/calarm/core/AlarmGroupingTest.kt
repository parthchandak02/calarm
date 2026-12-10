package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant

class AlarmGroupingTest {
    private fun member(id: String, fire: Instant, title: String = id, offset: AlarmOffset = AlarmOffset.TEN_MINUTES, busy: Boolean = false) =
        AlarmGrouping.Member(id, offset, fire, title, fire.plusSeconds(offset.leadSeconds), busy)

    @Test fun ringsInDifferentMinutesStaySeparateEvenSecondsApart() {
        val a = member("a", Instant.parse("2026-12-06T16:09:59Z"))
        val b = member("b", Instant.parse("2026-12-06T16:10:00Z"))
        assertEquals(2, AlarmGrouping.groups(listOf(a, b)).size)
    }

    @Test fun aGroupRingsAtItsEarliestMemberAndGroupsAreInTimeOrder() {
        val late = member("late", Instant.parse("2026-12-06T18:00:00Z"))
        val x = member("x", Instant.parse("2026-12-06T16:10:40Z"))
        val y = member("y", Instant.parse("2026-12-06T16:10:05Z"))
        val groups = AlarmGrouping.groups(listOf(late, x, y))
        assertEquals(listOf(Instant.parse("2026-12-06T16:10:05Z"), Instant.parse("2026-12-06T18:00:00Z")), groups.map { it.fireTime })
        assertEquals(2, groups[0].members.size)
    }

    @Test fun theEarlierStartingMeetingLeads() {
        val fire = Instant.parse("2026-12-06T16:10:00Z")
        val startsSoon = member("z_soon", fire, "Soon", AlarmOffset.TEN_MINUTES)
        val startsTomorrow = member("a_tomorrow", fire, "Tomorrow", AlarmOffset.ONE_DAY_BEFORE)
        assertEquals("z_soon", AlarmGrouping.groups(listOf(startsTomorrow, startsSoon)).single().primary.occurrenceId)
    }

    @Test fun titleCountsOtherMeetingsNotOtherOffsets() {
        val fire = Instant.parse("2026-12-06T16:10:00Z")
        val ordered = listOf(
            member("a", fire, "Review"),
            member("a", fire, "Review", AlarmOffset.ONE_MINUTE),
            member("b", fire, "Sync"),
        )
        assertEquals("Review + 1 more", AlarmGrouping.title(ordered))
        assertEquals("Review", AlarmGrouping.title(ordered.take(2)))
        assertEquals("", AlarmGrouping.title(emptyList()))
    }

    @Test fun noMemberIsLost() {
        val fire = Instant.parse("2026-12-06T16:10:00Z")
        val members = (0 until 50).map { member("m$it", fire.plusSeconds(it * 17L)) }
        assertEquals(50, AlarmGrouping.groups(members).sumOf { it.members.size })
    }
}
