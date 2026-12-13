package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.ZoneId
import java.util.Locale

class NextAlarmSnapshotTest {
    private fun ring(id: String, inSeconds: Long) = NextAlarmSnapshot.Ring(id, id.uppercase(), NOW.plusSeconds(inSeconds).toEpochMilli())

    @Test fun keepsOnlyUpcomingRingsSoonestFirst() {
        val snapshot = NextAlarmSnapshot.of(listOf(ring("later", 7_200), ring("gone", -60), ring("soon", 600)), null, NOW)
        assertEquals(listOf("soon", "later"), snapshot.rings.map { it.eventId })
        assertFalse(snapshot.truncated)
    }

    @Test fun capsRingsAndRemembersThatMoreExisted() {
        val many = (1..NextAlarmSnapshot.MAX_RINGS + 4).map { ring("r$it", it * 600L) }
        val snapshot = NextAlarmSnapshot.of(many, null, NOW)
        assertEquals(NextAlarmSnapshot.MAX_RINGS, snapshot.rings.size)
        assertTrue(snapshot.truncated)
        assertEquals(NextAlarmSnapshot.Board.Stale, snapshot.board(NOW.plusSeconds(1_000_000)))
    }

    @Test fun pauseAlreadyOverIsDropped() =
        assertNull(NextAlarmSnapshot.of(emptyList(), NOW.minusSeconds(1), NOW).pausedUntilMillis)

    @Test fun boardShowsNextAndTheFollowingTwoThenMovesOn() {
        val rings = listOf(ring("a", 60), ring("b", 120), ring("c", 180), ring("d", 240))
        val snapshot = NextAlarmSnapshot.of(rings, null, NOW)
        assertEquals(NextAlarmSnapshot.Board.Next(rings[0], rings.subList(1, 3)), snapshot.board(NOW))
        assertEquals(NextAlarmSnapshot.Board.Next(rings[3], emptyList()), snapshot.board(rings[2].fireTime))
        assertEquals(NextAlarmSnapshot.Board.Idle, snapshot.board(rings[3].fireTime))
    }

    @Test fun pauseWinsUntilItEnds() {
        val until = NOW.plusSeconds(3_600)
        val after = ring("after", 7_200)
        val snapshot = NextAlarmSnapshot.of(listOf(after), until, NOW)
        assertEquals(NextAlarmSnapshot.Board.Paused(until), snapshot.board(NOW))
        assertEquals(NextAlarmSnapshot.Board.Next(after, emptyList()), snapshot.board(until))
    }

    @Test fun fromPlanUsesTheGroupTitleAndLead() {
        val plan = AlarmPlanner.plan(listOf(event(id = "a_1", title = "Flight"), event(id = "b_1", title = "Busy", busyOnly = true)), NOW)
        val snapshot = NextAlarmSnapshot.fromPlan(plan.groups, null, NOW)
        assertEquals(listOf("a_1"), snapshot.rings.map { it.eventId })
        assertEquals("Flight + 1 more", snapshot.rings.single().title)
    }

    @Test fun roundTripsThroughJson() {
        val snapshot = NextAlarmSnapshot.of(listOf(ring("a", 60)), NOW.plusSeconds(30), NOW)
        assertEquals(snapshot, NextAlarmSnapshot.decode(NextAlarmSnapshot.encode(snapshot)))
    }

    @Test fun newerSchemaOrGarbageIsNotRead() {
        val newer = NextAlarmSnapshot(version = NextAlarmSnapshot.SCHEMA_VERSION + 1, rings = emptyList())
        assertNull(NextAlarmSnapshot.decode(NextAlarmSnapshot.encode(newer)))
        assertNull(NextAlarmSnapshot.decode("not json"))
        assertNull(NextAlarmSnapshot.decode(null))
    }

    @Test fun ringLabelNamesTheDayOnlyWhenItIsNotToday() {
        val zone = ZoneId.of("UTC")
        val today = NextAlarmSnapshot.ringLabel(NOW.plusSeconds(3_000), NOW, zone, Locale.US)
        val tomorrow = NextAlarmSnapshot.ringLabel(NOW.plusSeconds(86_400 + 3_000), NOW, zone, Locale.US)
        // The space before PM differs between JDKs, so only the parts are checked.
        assertTrue(today, today.startsWith("RINGS 4:50"))
        assertTrue(tomorrow, tomorrow.startsWith("RINGS MON 4:50"))
    }

    @Test fun pausedLabelReadsLikeIos() =
        assertEquals("PAUSED UNTIL MON 7 DEC", NextAlarmSnapshot.pausedLabel(NOW.plusSeconds(86_400), ZoneId.of("UTC"), Locale.US))
}
