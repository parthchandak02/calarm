package com.calarmapp.calarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.ZoneId
import java.util.Locale

class DepartureBoardTest {
    @Test fun countdownGroupsArePadded() =
        assertEquals(listOf("01", "02", "03", "04"), DepartureBoard.countdownGroups(NOW.plusSeconds(93_784), NOW))

    @Test fun countdownCapsDaysAndClampsPast() {
        assertEquals("99", DepartureBoard.countdownGroups(NOW.plusSeconds(200L * 86_400), NOW)[0])
        assertEquals(listOf("00", "00", "00", "00"), DepartureBoard.countdownGroups(NOW.minusSeconds(5), NOW))
    }

    @Test fun nextRingSkipsRungAlarms() {
        val rings = listOf(
            DepartureBoard.Ring("a", "A", NOW.minusSeconds(1)),
            DepartureBoard.Ring("b", "B", NOW.plusSeconds(60)),
            DepartureBoard.Ring("c", "C", NOW.plusSeconds(30)),
        )
        assertEquals("c", DepartureBoard.nextRing(rings, NOW)?.eventId)
        assertNull(DepartureBoard.nextRing(rings.take(1), NOW))
    }

    @Test fun boardSaysPausedInsteadOfCountingToAWithheldRing() {
        val ring = DepartureBoard.Ring("meet", "Meet", NOW.plusSeconds(3_600))
        val until = NOW.plusSeconds(86_400)
        assertEquals(DepartureBoard.Board.Paused(until), DepartureBoard.board(listOf(ring), until, NOW))
        assertEquals(DepartureBoard.Board.Paused(until), DepartureBoard.board(emptyList(), until, NOW))
        assertEquals(DepartureBoard.Board.Next(ring), DepartureBoard.board(listOf(ring), null, NOW))
        assertEquals("a pause that ended counts down again", DepartureBoard.Board.Next(ring), DepartureBoard.board(listOf(ring), NOW, NOW))
        assertEquals(DepartureBoard.Board.Idle, DepartureBoard.board(emptyList(), null, NOW))
    }

    @Test fun pausedDetailNamesTheResumeDay() =
        assertEquals(
            "Alarms ring again from Mon 14 Dec.",
            DepartureBoard.pausedDetail(java.time.Instant.parse("2026-12-14T00:00:00Z"), java.time.ZoneOffset.UTC, Locale.US),
        )

    @Test fun rowLabels() {
        assertEquals("−10m", DepartureBoard.rowLabel(event(), NOW))
        assertEquals("off", DepartureBoard.rowLabel(event(offsets = emptyList()), NOW))
        assertEquals("declined", DepartureBoard.rowLabel(event(offsets = emptyList(), declined = true), NOW))
        assertEquals("passed", DepartureBoard.rowLabel(event(startMinutesFromNow = 5), NOW))
        assertEquals("past", DepartureBoard.rowLabel(event(startMinutesFromNow = -5), NOW))
        assertEquals("too soon", DepartureBoard.rowLabel(event(), NOW, tooSoon = true))
    }

    @Test fun dayParts() {
        val zone = ZoneId.of("UTC")
        assertEquals(DepartureBoard.DayParts("TODAY", listOf("SUN", "6")), DepartureBoard.dayParts(NOW, NOW, zone, Locale.US))
        assertEquals("TOMORROW", DepartureBoard.dayParts(NOW.plusSeconds(86_400), NOW, zone, Locale.US).relative)
        assertEquals(listOf("TUE", "8", "DEC"), DepartureBoard.dayParts(NOW.plusSeconds(2 * 86_400), NOW, zone, Locale.US).tiles)
    }
}
